extends Camera3D

const VIEWS := [Vector3(0, 2.36, 6.5), Vector3(0, 1.35, -1.25), Vector3(-4.6, 0.52, 1.75)]
var view := 0
var _heading: Basis
@onready var car := get_parent() as RigidBody3D


func _ready() -> void:
	# Follow the car's displayed pose on every rendered frame.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF


func follow() -> void:
	_heading = car.get_global_transform_interpolated().basis
	_process(0.0)
	make_current()


func _process(delta: float) -> void:
	if not current and delta > 0:
		return
	if Input.is_action_just_pressed("camera_toggle_mode"):
		view = (view + 1) % VIEWS.size()
	var pose := car.get_global_transform_interpolated()
	var back := Input.is_action_pressed("camera_look_back")
	var offset: Vector3 = Vector3(0, 1.85, -6.6) if back else VIEWS[view]
	var direction := -pose.basis.z
	var level := Basis.looking_at(direction, Vector3.UP) if absf(direction.y) < 0.98 else _heading
	_heading = _heading.slerp(level, 1.0 - exp(-delta * 8.0)).orthonormalized()
	var basis_view := _heading if view == 0 else pose.basis
	var aim := Vector3(0, 1.05, 3.6 if back else -4.5)
	if view == 2 and not back:
		aim = Vector3(0, 0.53, 0)
	var start := pose.origin + basis_view.y * 1.12
	var end := pose.origin + basis_view * offset
	var ray := PhysicsRayQueryParameters3D.create(start, end, 13, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		end = hit.position + hit.normal * 0.16
	look_at_from_position(end, pose.origin + basis_view * aim, Vector3.UP)
