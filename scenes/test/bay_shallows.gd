extends Node3D

const Presets := preload("res://scripts/core/environment_presets.gd")
const VIEWS := [
	[Vector3(1.3, 1.35, 2.4), Vector3(0, -0.30, 0)],
	[Vector3(-1.1, 2.9, 0.1), Vector3(0.2, -0.5, -0.8)],
	[Vector3(-3.7, 0.65, 1.9), Vector3(0.1, -0.08, -0.6)],
]

var _view := 0
var _refract := true


func _ready() -> void:
	Presets.apply($WorldEnvironment, &"sf_golden_optimism", $Sun)
	_set_view()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"camera_toggle_mode"):
		_view = (_view + 1) % VIEWS.size()
		_set_view()
	if event.is_action_pressed(&"camera_look_back"):
		_refract = not _refract
		$BayShallows/Surface.set_instance_shader_parameter("refraction", float(_refract))


func _set_view() -> void:
	var origin: Vector3 = $BayShallows/CrissyField.global_position
	$Camera3D.position = origin + VIEWS[_view][0]
	$Camera3D.look_at(origin + VIEWS[_view][1])
