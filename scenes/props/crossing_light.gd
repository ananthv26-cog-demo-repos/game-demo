extends SpotLight3D
## Road-facing optic under the long arm of a coastal wayfinder.

const Clock := preload("res://scenes/world/city_clock.gd")
const HEAD := Vector3(-0.83, 4.85, 0)
var _clock: Clock


func _init(clock: Clock, fixture: Transform3D, junction: Vector3) -> void:
	_clock = clock
	position = fixture * HEAD
	# Tilt down toward the near stripes rather than firing across at the far windows.
	var aim := position.lerp(junction, 0.58)
	aim.y = junction.y
	basis = Basis.looking_at(aim - position)
	spot_range = 25
	spot_angle = 62
	spot_attenuation = 1.25
	spot_angle_attenuation = 1.4
	light_color = Color("ffe4c3")
	light_specular = 0.10
	light_volumetric_fog_energy = 0.025
	distance_fade_enabled = true
	distance_fade_begin = 58
	distance_fade_length = 30
	clock.minute_changed.connect(_update)
	_update(clock.weekday, clock.minute)


func _update(_day: int, _minute: int) -> void:
	light_energy = 16.0 * _clock.night_fraction()
	visible = light_energy > 0
