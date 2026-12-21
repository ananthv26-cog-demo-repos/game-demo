extends Node3D

@export var rain: GPUParticles3D
@export var canopy: MeshInstance3D

@onready var pavement: AudioStreamPlayer = $Pavement
@onready var sheltered: AudioStreamPlayer = $Canopy

var _wet := 0.0
var _cover := 0.0


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var raining := is_instance_valid(rain) and rain.is_visible_in_tree() and rain.emitting
	var covered := camera != null and _under_canopy(camera.global_position)
	_wet = move_toward(_wet, float(raining), delta * 2.0)
	_cover = move_toward(_cover, float(covered), delta * 3.0)
	# Keep both loops in motion through cuts. Some street noise spills in at the sides.
	pavement.volume_linear = _wet * 0.25 * cos(_cover * 1.36)
	sheltered.volume_linear = _wet * 0.21 * sin(_cover * PI * 0.5)


func _under_canopy(listener: Vector3) -> bool:
	if not is_instance_valid(canopy) or not canopy.is_visible_in_tree():
		return false
	# The test street is visual-only. Use the actual canopy footprint, not a camera preset.
	var bounds := canopy.get_aabb()
	bounds.position.y -= 5.0
	bounds.size.y = 5.0
	return bounds.has_point(canopy.to_local(listener))
