extends Node3D


func _ready() -> void:
	$WorldEnvironment.set_meta(&"tuning_sun", $Sun)
	get_node("/root/TuningLab").apply_tuning.call_deferred({"environment": {"preset": "sf_golden_optimism"}})
	_slab(Vector3(0, -2.2, 10), Vector3(40, 2, 20))
	_slab(Vector3(6, -2.2, -6), Vector3(4, 2, 12))
	_slab(Vector3(0, -3.23, -4.75), Vector3(8, 1, 10.4), -0.31)
	var area := Area3D.new()
	area.collision_layer = 64
	area.collision_mask = 0
	area.add_to_group("swimmable")
	area.position.y = -2
	add_child(area)
	var volume := CollisionShape3D.new()
	volume.shape = BoxShape3D.new()
	volume.shape.size = Vector3(2000, 100, 2000)
	volume.position.y = -50
	area.add_child(volume)
	var water := MeshInstance3D.new()
	water.mesh = PlaneMesh.new()
	water.mesh.size = Vector2(2000, 2000)
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/player/test_water.gdshader")
	water.material_override = material
	area.add_child(water)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _slab(center: Vector3, size: Vector3, tilt := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = center
	body.rotation.x = tilt
	add_child(body)
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	body.add_child(collider)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	material.normal_enabled = true
	material.normal_texture = preload("res://assets/textures/concrete/nor_gl.png")
	material.roughness_texture = preload("res://assets/textures/concrete/rough.jpg")
	material.metallic_texture = preload("res://assets/textures/concrete/arm.jpg")
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.25
	mesh.material_override = material
	body.add_child(mesh)
