extends Node3D
## All four surveyed lots share one streaming cell. Local origin is Sixteenth.
const CELL := Vector2i(-9, 12)
const LOTS := ["201006.0006793", "201006.0008576", "201006.0066127", "201006.0011062"]
const MODEL := preload("res://assets/models/landmarks/mission_fronts.glb")
var finish := ShaderMaterial.new()
var lights: Array[OmniLight3D] = []


func _init(world: Node3D, site: Array) -> void:
	name = "MissionFronts"
	position = Vector3(site[0].x, 0, site[0].y)
	rotation.y = site[1]
	finish.shader = preload("mission_fronts.gdshader")
	finish.set_shader_parameter("plaster", preload("res://assets/textures/concrete/diff.jpg"))
	finish.set_shader_parameter("relief", preload("res://assets/textures/concrete/nor_gl.png"))
	finish.set_shader_parameter("arm", preload("res://assets/textures/concrete/arm.jpg"))
	finish.set_shader_parameter("brick", preload("res://assets/textures/factory_brick/diff.jpg"))
	finish.set_shader_parameter("brick_normal", preload("res://assets/textures/factory_brick/nor_gl.jpg"))
	finish.set_shader_parameter("brick_arm", preload("res://assets/textures/factory_brick/arm.jpg"))
	finish.set_shader_parameter("steel", preload("res://assets/textures/metal/metal.jpg"))
	finish.set_shader_parameter("rooms", preload("res://assets/textures/interiors/rooms.jpg"))
	finish.set_shader_parameter("shops", preload("res://assets/textures/interiors/shops.jpg"))
	finish.set_shader_parameter("produce", preload("res://assets/textures/soma_mission/mercado.jpg"))
	finish.set_shader_parameter("enamel", preload("res://assets/textures/soma_mission/sixteenth_enamel.png"))
	finish.set_shader_parameter("pasteups", preload("res://assets/textures/soma_mission/sixteenth_pasteups.webp"))
	finish.set_shader_parameter("wear", preload("res://assets/textures/soma_mission/sixteenth_wear.webp"))
	var model := MODEL.instantiate()
	add_child(model)
	for part: MeshInstance3D in model.get_children():
		var anchor := part.position
		part.material_override = finish
		if part.name.ends_with("Detail"):
			var base := model.get_node(String(part.name).trim_suffix("Detail")) as Node3D
			anchor = Vector3(base.position.x, 0, base.position.z)
			part.set_instance_shader_parameter("anchor_offset", part.basis.inverse() * (part.position - anchor))
			part.visibility_range_end = 95
			part.visibility_range_end_margin = 8
			part.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		else:
			part.create_trimesh_collision()
		var at := transform * anchor
		part.position.y += world.ground_height(Vector2(at.x, at.z))
		match part.name:
			&"Sol":
				_spill(part, Vector3(0,3.55,3.36), "ffb44a")
				_spill(part, Vector3(0,8.22,2.8), "ff4934")
			&"Este":
				_spill(part, Vector3(2.9,2.37,1.52), "ffcb88")
			&"Burbuja":
				_spill(part, Vector3(0,2.89,1.13), "83cdff")
			&"Orbital":
				_spill(part, Vector3(7.55,3.54,1.6), "70eee7")
				_spill(part, Vector3(11.12,3.54,-3.5), "ffbb7e")
	world.clock.minute_changed.connect(_lighting.bind(world.clock))
	_lighting(0, 0, world.clock)


func _spill(part: Node3D, offset: Vector3, tint: String) -> void:
	var light := OmniLight3D.new()
	light.position = offset
	light.light_color = Color(tint)
	light.light_specular = 0.24
	light.omni_range = 8.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60
	light.distance_fade_length = 20
	part.add_child(light)
	lights.append(light)


func _lighting(_day: int, _minute: int, clock: Node) -> void:
	var night: float = clock.night_fraction()
	finish.set_shader_parameter("night", night)
	for light in lights:
		light.visible = night > 0
		light.light_energy = 6.5 * night
