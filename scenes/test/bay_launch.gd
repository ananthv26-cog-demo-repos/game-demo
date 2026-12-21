extends CharacterBody3D

const Landing := preload("res://scripts/water/landing.gd")

# Dock-only player fixture for trying the route without loading the city.
var controls_enabled := true
var water := StandardMaterial3D.new()


func _ready() -> void:
	var world := $"../Environment" as WorldEnvironment
	EnvironmentPresets.apply(world, &"sf_golden_optimism", $"../Sun")
	world.environment.volumetric_fog_density = 0.002
	var bay := MeshInstance3D.new()
	bay.mesh = PlaneMesh.new()
	bay.mesh.size = Vector2(4000, 4000)
	water.albedo_color = Color("#227089")
	water.albedo_texture = preload("res://assets/textures/concrete/diff.jpg")
	water.normal_enabled = true
	water.normal_texture = preload("res://assets/textures/asphalt/nor_gl.png")
	water.normal_scale = 0.47
	water.roughness_texture = preload("res://assets/textures/concrete/rough.jpg")
	water.roughness = 0.21
	water.metallic_texture = preload("res://assets/textures/concrete/arm.jpg")
	water.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	water.uv1_scale = Vector3(250, 690, 1)
	bay.material_override = water
	bay.position = Vector3(500, -2, 0)
	$"../BayTravel".add_child(bay)
	position = Vector3(370.5, -1.12, -101.7)
	$Camera.position = Vector3(-2.4, 2.4, -2.3)
	$Camera.look_at(Vector3(374, -1.4, -100))


func _process(delta: float) -> void:
	water.uv1_offset.x += 0.04 * delta
	if controls_enabled:
		position.z = clampf(position.z + Input.get_axis("move_back", "move_forward") * delta * 3,
			_nearest_dock() - Landing.WALK_LIMIT, _nearest_dock() + Landing.WALK_LIMIT)


func _nearest_dock() -> float:
	return -100.0 if position.z < 44 else 188.0


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
