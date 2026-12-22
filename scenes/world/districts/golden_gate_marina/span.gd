extends Node3D
## The imported crossing owns the deck, rails, cables, lights and collision.
const ELEVATION := preload("res://assets/models/landmarks/gate_steel.glb")
var steel := ShaderMaterial.new()
var joinery := ShaderMaterial.new()
var uplights: Array[SpotLight3D] = []
@onready var world := get_tree().get_first_node_in_group(&"sf_world")


func _ready() -> void:
	for finish in [steel, joinery]:
		finish.shader = preload("span.gdshader")
		finish.set_shader_parameter("coating", preload("res://assets/textures/presidio/gate_coating.webp"))
		finish.set_shader_parameter("bronze", preload("res://assets/textures/presidio/gate_bronze.png"))
		finish.set_shader_parameter("plate", preload("res://assets/textures/metal/diff.jpg"))
		finish.set_shader_parameter("relief", preload("res://assets/textures/metal/nor_gl.png"))
		finish.set_shader_parameter("metal", preload("res://assets/textures/metal/metal.jpg"))
		finish.set_shader_parameter("rough", preload("res://assets/textures/metal/rough.jpg"))
	joinery.set_shader_parameter("authored", true)
	for part: MeshInstance3D in [$Portals, $Trusses, $Details, $Roadway]:
		for surface in part.mesh.get_surface_count():
			var base := part.mesh.surface_get_material(surface) as StandardMaterial3D
			match base.resource_name:
				"International Orange", "Flange":
					part.set_surface_override_material(surface, steel)
				"US101":
					var road := base.duplicate() as StandardMaterial3D
					road.roughness = 1.0
					road.metallic_specular = 0.24
					part.set_surface_override_material(surface, road)
	for z in [-640, 640]:
		for yaw in [0.0, PI]:
			var elevation := ELEVATION.instantiate() as Node3D
			elevation.position.z = z
			elevation.rotation.y = yaw
			add_child(elevation)
			for part: MeshInstance3D in elevation.get_children():
				part.material_override = joinery
				part.visibility_range_end = 100.0 if part.name == &"Fasteners" else 650.0
				part.visibility_range_end_margin = 12.0
				part.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			for x in [-16, 16]:
				var light := SpotLight3D.new()
				elevation.add_child(light)
				light.position = Vector3(x, 66.0, 13.5)
				light.rotation.x = deg_to_rad(75.0)
				light.light_color = Color("ffe6c5")
				light.spot_angle = 19.0
				light.spot_angle_attenuation = 0.5
				light.spot_range = 182.0
				light.spot_attenuation = 0.45
				light.distance_fade_enabled = true
				light.distance_fade_begin = 1150
				light.distance_fade_length = 400
				light.visible = false
				uplights.append(light)
	if world:
		world.clock.minute_changed.connect(_wash)
		_wash(world.clock.weekday, world.clock.minute)


func _wash(_day: int, _minute: int) -> void:
	var night: float = world.clock.night_fraction()
	for finish in [steel, joinery]:
		finish.set_shader_parameter("amber", 0.24 * night)
	for light in uplights:
		light.visible = night > 0.0
		light.light_energy = 5.0 * night
