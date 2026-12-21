extends Node3D

@export var rain: GPUParticles3D
@export var shelter: Node3D

@onready var pavement: AudioStreamPlayer = $Pavement
@onready var sheltered: AudioStreamPlayer = $Canopy

var _wet := 0.0
var _cover := 0.0
var _cover_bounds := AABB()


func _ready() -> void:
	if not is_instance_valid(shelter):
		return
	# Both the imported shelter and its procedural fallback follow the street grade.
	var to_shelter := shelter.global_transform.affine_inverse()
	for mesh: MeshInstance3D in shelter.find_children("*", "MeshInstance3D", true, false):
		var bounds := to_shelter * mesh.global_transform * mesh.get_aabb()
		_cover_bounds = _cover_bounds.merge(bounds)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var raining := is_instance_valid(rain) and rain.is_visible_in_tree() and rain.emitting
	var covered := camera != null and _under_canopy(camera.global_position)
	_wet = move_toward(_wet, float(raining), delta * 2.0)
	_cover = move_toward(_cover, float(covered), delta * 3.0)
	# Keep both loops in motion through cuts. Some street noise spills in at the sides.
	pavement.volume_linear = _wet * 0.25 * cos(_cover * 1.36)
	sheltered.volume_linear = _wet * 0.26 * sin(_cover * PI * 0.5)


func _under_canopy(listener: Vector3) -> bool:
	if not is_instance_valid(shelter) or not shelter.is_visible_in_tree():
		return false
	return _cover_bounds.has_point(shelter.to_local(listener))
