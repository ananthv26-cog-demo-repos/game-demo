extends RefCounted

const Fitout := preload("res://scenes/interiors/fitout.gd")
const Blocks := preload("blocks.gd")
const BAYS := preload("res://assets/models/landmarks/painted_bays.glb")
const CAFE := preload("res://assets/models/landmarks/terrace_cafe.glb")
var finishes := {}


func _window(index: int, shop: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lookdev_storefront.gdshader")
	mat.set_shader_parameter("interior_map", preload("res://assets/textures/interiors/shops.jpg")
		if shop else preload("res://assets/textures/interiors/rooms.jpg"))
	mat.set_shader_parameter("rough_map", preload("res://assets/textures/metal/rough.jpg"))
	mat.set_shader_parameter("normal_map", preload("res://assets/textures/metal/nor_gl.png"))
	mat.set_shader_parameter("metal_map", preload("res://assets/textures/metal/metal.jpg"))
	mat.set_shader_parameter("variant", float(index))
	mat.set_shader_parameter("shop", shop)
	return mat


func _materials(parent: Node3D, index: int) -> Dictionary:
	var kit := Fitout.new(parent)
	var metal := kit._finish_material("metal")
	var trim := kit._finish_material("concrete")
	var warm := kit._finish_material("diffuser/ffd797")
	kit.finish()
	var paint := trim.duplicate() as StandardMaterial3D
	paint.albedo_color = Color(Blocks.PAINTS[index])
	var enamel := paint.duplicate() as StandardMaterial3D
	enamel.albedo_color = paint.albedo_color.darkened(0.46)
	enamel.roughness = 0.45
	var brass := metal.duplicate() as StandardMaterial3D
	brass.albedo_color = Color("edb570")
	metal.albedo_color = Color("526976")
	return {
		"Body": paint, "Stone": trim, "Trim": trim, "Brass": brass, "Steel": metal,
		"Enamel": enamel, "Patina": metal, "Roof": metal, "Awning": enamel,
		"Room": _window(index, false), "Light": warm, "Shop": _window(index, true),
		"Pane": _window(index + 1, false)
	}


func house(parent: Node3D, pos: Vector3, yaw: float, index: int) -> void:
	var style := posmod(index, Blocks.PAINTS.size())
	if not finishes.has(style):
		finishes[style] = _materials(parent, style)
	var model := (CAFE if index % 4 == 0 else BAYS).instantiate() as Node3D
	model.position = pos
	model.rotation.y = yaw
	var facade := model.get_child(0) as MeshInstance3D
	for i in facade.mesh.get_surface_count():
		var slot := facade.mesh.surface_get_material(i).resource_name
		facade.set_surface_override_material(i, finishes[style][slot])
	var cellar := Fitout.new(model)
	cellar.part("concrete", Vector3(0, -2.25, -6), Vector3(8.97, 3.1, 11.98), "97847a")
	cellar.block(Vector3(0, 5, -6), Vector3(8.99, 15 if index % 4 == 0 else 19, 12))
	cellar.finish()
	parent.add_child(model)


func tower(parent: Node3D, base: Vector3) -> void:
	var tower_root := Node3D.new()
	tower_root.name = "CoitTower"
	tower_root.position = base
	parent.add_child(tower_root)
	var kit := Fitout.new(tower_root)
	# Fluted concrete shaft, stepped observation gallery and open lantern.
	for band in [[1, 10, 19], [6, 1, 19.6], [7, 1, 15], [30, 46, 11.9],
			[52, 1.2, 13], [53, 0.8, 13.8], [59.3, 1.2, 14], [60.5, 1.3, 13.55],
			[61.5, 0.6, 14.25], [63, 2.4, 10.5]]:
		kit.part("concrete", Vector3.UP * band[0], Vector3(band[2], band[1], band[2]), "fff1d7", "round")
	kit.part("diffuser", Vector3.UP * 60, Vector3(13.85, 0.12, 13.85), "62fcff", "round")
	for i in 12:
		var angle := TAU * i / 12
		var axis := Vector3(sin(angle), 0, cos(angle))
		kit.part("concrete", axis * 5.66 + Vector3.UP * 29, Vector3(1.54, 46, 1.5), "fff4e2", "round")
		kit.part("concrete", axis * 6.05 + Vector3.UP * 56, Vector3(1.24, 6, 1.25), "ffefd6", "box", Vector3.UP * angle)
		kit.part("diffuser", axis * 5.45 + Vector3.UP * 55.8, Vector3(0.11, 4.75, 0.14), "ffb459")
		kit.part("metal", axis * 6.24 + Vector3.UP * 54, Vector3(3.4, 0.1, 0.15), "af8857", "box", Vector3.UP * angle)
		for level in [15, 26, 37, 48]:
			if i % 3 == 0:
				kit.part("metal", axis * 6.42 + Vector3.UP * level, Vector3(0.64, 1.8, 0.12), "213640", "box", Vector3.UP * angle)
	kit.finish()
	var shell := StaticBody3D.new()
	for band in [[1, 11, 9.5], [35, 58, 6.3]]:
		var collider := CollisionShape3D.new()
		collider.shape = CylinderShape3D.new()
		collider.shape.radius = band[2]
		collider.shape.height = band[1]
		collider.position.y = band[0]
		shell.add_child(collider)
	tower_root.add_child(shell)


func signpost(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var post := Node3D.new()
	post.position = pos
	post.rotation.y = yaw
	parent.add_child(post)
	var kit := Fitout.new(post)
	kit.part("metal", Vector3.UP * 1.95, Vector3(0.09, 3.9, 0.09), "697b7b", "round")
	for i in 2:
		var face := Vector3.UP * i * PI / 2
		var center := Vector3.UP * (3.6 - i * 0.43)
		kit.part("concrete", center, Vector3(1.88, 0.38, 0.07), "ffffff", "box", face)
		for side in [0, 1]:
			var text := Label3D.new()
			text.text = "LOMBARD   ST" if i == 0 else "HYDE   ST"
			text.font_size = 72
			text.pixel_size = 0.0032
			text.outline_size = 0
			text.modulate = Color("101721")
			text.rotation = face + Vector3.UP * PI * side
			text.position = center + text.basis.z * 0.039
			post.add_child(text)
	kit.finish()
