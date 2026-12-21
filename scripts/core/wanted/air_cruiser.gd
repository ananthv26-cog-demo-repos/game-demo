extends Node3D

const Hull := preload("cruiser_hull.gd")
const RED := Color("ff1237")
const BLUE := Color("1264ff")

var route: Curve3D
var speed := 15.0
var distance := 0.0
var _beacon := OmniLight3D.new()
var _lamp := SpotLight3D.new()
var _motor := AudioStreamPlayer3D.new()
var _kit := MeshInstance3D.new()
var _time := 0.0


func _ready() -> void:
	# This moves every rendered frame, so it needs no smoothing between physics ticks.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	var shell := MeshInstance3D.new()
	shell.mesh = Hull.body()
	shell.scale = Hull.SCALE
	shell.position.z = 0.22
	shell.visibility_range_end = 350
	add_child(shell)
	_kit.mesh = Hull.hardware()
	_kit.position.z = shell.position.z
	_kit.visibility_range_end = shell.visibility_range_end
	add_child(_kit)

	_beacon.position.y = 1.68
	_beacon.omni_range = 21.0
	_beacon.light_volumetric_fog_energy = 0.26
	_lamp.position = Vector3(0, -0.14, -1.46)
	_lamp.light_color = Color("d6eeff")
	_lamp.light_energy = 22
	_lamp.shadow_enabled = true
	_lamp.distance_fade_shadow = 48
	_lamp.light_volumetric_fog_energy = 2.3
	_lamp.spot_angle = 13
	_lamp.spot_range = 36
	_lamp.spot_attenuation = 0.65
	for light: Light3D in [_lamp, _beacon]:
		light.distance_fade_enabled = true
		light.distance_fade_begin = 80
		light.distance_fade_length = 35
		add_child(light)
	_motor.stream = preload("res://assets/audio/low_flyby.wav")
	_motor.unit_size = 12
	_motor.max_distance = 105
	_motor.max_db = -5
	_motor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	add_child(_motor)
	_process(0.0)
	if DisplayServer.get_name() != "headless":
		_motor.play()


func _sample(offset: float) -> Vector3:
	return route.sample_baked(fposmod(distance + offset, route.get_baked_length()), true)


func _process(delta: float) -> void:
	_time += delta
	distance = fposmod(distance + speed * delta, route.get_baked_length())
	position = _sample(0.0)
	# Average curvature either side of the nose so the bank leads the corner.
	var incoming := _sample(-12).direction_to(position)
	var outgoing := position.direction_to(_sample(12))
	var turn := Vector2(incoming.z, incoming.x).angle_to(Vector2(outgoing.z, outgoing.x))
	var bank := clampf(atan(speed * speed * turn / (12.0 * 9.81)), -0.43, 0.43)
	basis = Basis.looking_at(incoming + outgoing) * Basis(Vector3.BACK, bank)
	_lamp.rotation = Vector3(-1.05, sin(_time * 0.85) * 0.65, 0.0)
	_motor.pitch_scale = speed / 18.0 + 0.21 * outgoing.y

	var phase := fposmod(_time, 1.1)
	var flash := 1.0 - smoothstep(0.09, 0.21, fposmod(phase, 0.55))
	_beacon.light_color = RED if phase < 0.55 else BLUE
	_beacon.light_energy = 3.8 * flash
	_kit.set_instance_shader_parameter(&"flash", Vector2(flash, 0) if phase < 0.55 else Vector2(0, flash))
