extends RefCounted
## One articulated light per ship; the GLB embeds its SpotLight3D under the hull.

const Clock := preload("res://scenes/world/city_clock.gd")
const FINISH := preload("res://shaders/police_running_lights.gdshader")
const PIVOT := Vector3(-0.505, -0.29, 0)

var beam: SpotLight3D
var _paint := ShaderMaterial.new()
var _clock: Clock


func _init(ship: Node3D, phase: float) -> void:
	beam = ship.find_children("*", "SpotLight3D", true, false)[0]
	var hull := beam.get_parent() as MeshInstance3D
	var maps := hull.get_active_material(0) as StandardMaterial3D
	_paint.shader = FINISH
	_paint.set_shader_parameter("paint", maps.albedo_texture)
	_paint.set_shader_parameter("bump", maps.normal_texture)
	_paint.set_shader_parameter("metal_rough", maps.metallic_texture)
	_paint.set_shader_parameter("phase", phase)
	_paint.set_shader_parameter("pivot", PIVOT)
	hull.material_override = _paint
	hull.extra_cull_margin = 0.4
	beam.light_color = Color("cce6ff")
	# Keep the pool readable through the sweep without a hot wet-road reflection.
	beam.spot_attenuation = 0.65
	beam.spot_range = 22.0
	beam.spot_angle = 16.0
	beam.spot_angle_attenuation = 1.6
	beam.light_specular = 0.06
	beam.light_volumetric_fog_energy = 1.6
	beam.shadow_enabled = true
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 52.0
	beam.distance_fade_length = 16.0
	# Never leave an unshadowed cone behind walls as the camera retreats.
	beam.distance_fade_shadow = beam.distance_fade_begin + beam.distance_fade_length
	_clock = ship.get_tree().get_first_node_in_group(&"city_clock") as Clock
	if _clock:
		_clock.minute_changed.connect(_update_light)
	_update_light()


func _update_light(_day := 0, _minute := 0) -> void:
	var night := _clock.night_fraction() if _clock else 1.0
	beam.light_energy = 18.0 * night
	beam.visible = night > 0.0
	_paint.set_shader_parameter("power", night)


func aim_at(target: Vector3) -> void:
	var aim := PIVOT.direction_to(beam.get_parent_node_3d().to_local(target))
	_paint.set_shader_parameter("gimbal", Basis(Quaternion(Vector3.LEFT, aim)))
	beam.position = PIVOT + aim * 0.34
	beam.look_at(target, Vector3.FORWARD if absf(aim.y) > 0.9 else Vector3.UP)
