extends Node3D

const MODEL := preload("res://assets/models/drones/police_searchlight_drone.glb")
const MOTOR := preload("res://scenes/audio/patrol_sound.tscn")
const FINISH := preload("res://shaders/police_running_lights.gdshader")
const TURN := 2.8
# Centre of the under-nose hinge in the original mesh's coordinates.
const PIVOT := Vector3(-0.505, -0.29, 0)

var a: Vector2
var b: Vector2
var route := Curve2D.new()
var beam: SpotLight3D
var motor: AudioStreamPlayer3D
var _world: Node
var _paint := ShaderMaterial.new()
var _phase := 0.0
var _distance := 0.0
var _speed := 4.7
var _bank := 0.0


func setup(world: Node, start: Vector2, end: Vector2, focus: Vector2, arrival: bool) -> void:
	_world = world
	# Fly in from the far intersection. On arrival, start partway through a pass.
	a = start if start.distance_to(focus) > end.distance_to(focus) else end
	b = end if a == start else start
	_phase = fposmod(a.x + a.y, TAU)
	var forward := a.direction_to(b)
	var side := forward.orthogonal() * TURN
	var handle := forward * TURN * 4.0 / 3.0
	var first := a + forward * TURN
	var last := b - forward * TURN
	route.bake_interval = 0.25
	route.add_point(first + side)
	route.add_point(last + side, Vector2.ZERO, handle)
	route.add_point(last - side, handle)
	route.add_point(first - side, Vector2.ZERO, -handle)
	route.add_point(first + side, -handle)
	if arrival:
		_distance = maxf(0.0, (focus - first).dot(forward) - 24.0)


func _ready() -> void:
	var model := MODEL.instantiate() as Node3D
	model.scale *= 1.65
	add_child(model)
	var hull := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var maps := hull.get_active_material(0) as StandardMaterial3D
	_paint.shader = FINISH
	_paint.set_shader_parameter("paint", maps.albedo_texture)
	_paint.set_shader_parameter("bump", maps.normal_texture)
	_paint.set_shader_parameter("metal_rough", maps.metallic_texture)
	_paint.set_shader_parameter("phase", _phase)
	_paint.set_shader_parameter("pivot", PIVOT)
	hull.material_override = _paint
	hull.extra_cull_margin = 0.4
	hull.visibility_range_end = 190.0
	hull.visibility_range_end_margin = 30.0
	hull.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	beam = model.find_children("*", "SpotLight3D", true, false)[0]
	beam.light_color = Color("cce6ff")
	beam.light_energy = 42.0
	beam.light_volumetric_fog_energy = 14.0
	beam.spot_range = 23.0
	beam.spot_angle = 13.0
	beam.spot_angle_attenuation = 1.2
	beam.shadow_enabled = true
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = 85.0
	beam.distance_fade_shadow = 32.0
	beam.distance_fade_length = 18.0
	motor = MOTOR.instantiate()
	add_child(motor)
	_physics_process(0.0)
	motor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP


func _point(offset: float) -> Vector2:
	return route.sample_baked(fposmod(_distance + offset, route.get_baked_length()))


func _physics_process(delta: float) -> void:
	_phase += delta
	var here := _point(0)
	var heading := _point(-1.5).direction_to(_point(1.5))
	var bend := heading.angle_to(here.direction_to(_point(5)))
	var cruise := 6.2 + 0.6 * sin(_phase * 0.43)
	_speed = move_toward(_speed, lerpf(cruise, 2.7, smoothstep(0.03, 0.5, absf(bend))), 4.0 * delta)
	_bank = lerpf(_bank, clampf(-bend, -0.28, 0.28), 1.0 - exp(-5.0 * delta))
	var altitude: float = _world.ground_height(here) + 9.6 + 0.17 * sin(1.9 * _phase)
	global_position = Vector3(here.x, altitude, here.y)
	var forward := Vector3(heading.x, 0, heading.y)
	global_basis = Basis.looking_at(forward).rotated(forward, -_bank)
	rotate_object_local(Vector3.RIGHT, -0.018 * _speed)
	var sweep := heading.orthogonal() * sin(_phase * 1.24) * 4.5
	var scan := _point(5.0) + sweep
	var target := Vector3(scan.x, _world.ground_height(scan), scan.y)
	var aim := PIVOT.direction_to(beam.get_parent_node_3d().to_local(target))
	_paint.set_shader_parameter("gimbal", Basis(Quaternion(Vector3.LEFT, aim)))
	beam.position = PIVOT + aim * 0.34
	beam.look_at(target, forward)
	motor.pitch_scale = 0.88 + _speed * 0.023 + absf(_bank) * 0.16
	_distance = fposmod(_distance + _speed * delta, route.get_baked_length())
