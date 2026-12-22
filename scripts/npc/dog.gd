extends Node3D
## A companion belongs to the walker's stream lifetime, not the interactive NPC roster.

const Pose := preload("res://scripts/npc/local_pose.gd")
const BREEDS := [
	preload("res://assets/models/characters/dog_golden.glb"),
	preload("res://assets/models/characters/dog_collie.glb"),
]
const LEASH := preload("res://scripts/npc/leash.tres")
const CLEARANCE_RADIUS := 0.185
const CLEARANCE_HEIGHT := 0.53
const CLEARANCE_OFFSET := Vector3.UP * 0.30
const RETURN_STEP := 0.075

var _walker: CharacterBody3D
var _pose: Pose
var _rig: Skeleton3D
var _neck: int
var _player: AnimationPlayer
var _leash := MeshInstance3D.new()
var _loop := MeshInstance3D.new()
var _phase: float
var _orbit: float
var _heading: float
var _pace: float
var _speed := 0.0
var _route_clearance: PhysicsShapeQueryParameters3D
var _returning_to_full_motion := false


func _init(pose: Pose, identity: int) -> void:
	name = "Dog"
	top_level = true
	_pose = pose
	_phase = (identity % 100) * 0.1
	var breed := identity % BREEDS.size()
	var model := BREEDS[breed].instantiate() as Node3D
	add_child(model)
	_rig = model.get_node("purebind_armature/Skeleton3D")
	_neck = _rig.find_bone("neck2")
	_pace = 0.96 if breed == 0 else 0.79
	_player = model.get_node("AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in [&"Idle", &"Walking", &"Running"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.play(&"Idle")
	_player.advance(fmod(_phase, 4.0))
	_leash.name = "Leash"
	_leash.mesh = LEASH
	_leash.extra_cull_margin = 0.3
	_leash.visibility_range_end = 36
	add_child(_leash)
	var strap := TorusMesh.new()
	strap.outer_radius = 0.064
	strap.inner_radius = 0.048
	strap.rings = 16
	strap.ring_segments = 6
	strap.material = LEASH.material
	_loop.mesh = strap
	_loop.visibility_range_end = 14
	_loop.set_instance_shader_parameter(&"handle", true)
	add_child(_loop)


func _ready() -> void:
	_walker = get_parent()
	_orbit = _walker.global_rotation.y
	_heading = _orbit
	global_position = _walker.to_global(Vector3(-0.65, 0, -0.15))
	global_rotation.y = _heading
	_update_leash()


func _physics_process(delta: float) -> void:
	var origin := _walker.global_position
	var route_motion := false
	if _walker.is_physics_processing():
		delta = _walker.get("motion_step_delta")
		route_motion = _walker.get("route_motion") == true
		_phase += _walker.velocity.length() * delta if route_motion else _walker.get_position_delta().length()
	var entering_route := route_motion and _leash.visible
	if _leash.visible == route_motion:
		_leash.visible = not route_motion
		_loop.visible = not route_motion
	if delta == 0.0:
		if entering_route:
			_returning_to_full_motion = true
			var p := global_position
			p.y = _walker.call(&"route_floor", Vector2(p.x, p.z))
			global_position = _clear_route_step(origin, p)
		return
	# Follow an arc through a U-turn instead of cutting through the walker's legs.
	_orbit = rotate_toward(_orbit, _walker.global_rotation.y, 4.0 * delta)
	var side := Basis(Vector3.UP, _orbit)
	var offset := Vector3(-0.65, 0, -0.18 - 0.18 * sin(_phase))
	var goal := origin + side * offset
	if not route_motion:
		var obstacle := PhysicsRayQueryParameters3D.create(
			origin + Vector3.UP * 0.38, goal + Vector3.UP * 0.38 - side.x * 0.2, 1 | 2 | 4 | 8)
		obstacle.exclude = [_walker.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(obstacle).is_empty():
			goal = origin + side * Vector3(-0.34, 0, 0.7)
	var next := global_position.lerp(goal, 1.0 - exp(-10.0 * delta))
	var up := Vector3.UP
	if route_motion:
		_returning_to_full_motion = true
		next.y = _walker.call(&"route_floor", Vector2(next.x, next.z))
		next = _clear_route_step(origin, next)
	else:
		next.y = origin.y
		var floor_ray := PhysicsRayQueryParameters3D.create(next + Vector3.UP * 0.38, next + Vector3.DOWN * 0.6, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(floor_ray)
		if not hit.is_empty() and hit.normal.y > 0.8:
			next.y = hit.position.y
			up = hit.normal
		if _returning_to_full_motion:
			_returning_to_full_motion = global_position.distance_squared_to(next) > RETURN_STEP * RETURN_STEP
			next = global_position.move_toward(next, RETURN_STEP)
	var step := next - global_position
	step.y = 0
	var speed := step.length() / delta
	if speed > 0.15:
		_heading = rotate_toward(_heading, atan2(-step.x, -step.z), delta * 8.0)
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _heading).slide(up)
	global_transform = Transform3D(Basis.looking_at(forward, up), next)
	_animate(delta, speed)
	if not route_motion:
		_update_leash()


func _clear_route_step(origin: Vector3, target: Vector3) -> Vector3:
	if _route_clearance == null:
		var capsule := CapsuleShape3D.new()
		capsule.radius = CLEARANCE_RADIUS
		capsule.height = CLEARANCE_HEIGHT
		_route_clearance = PhysicsShapeQueryParameters3D.new()
		_route_clearance.shape = capsule
		_route_clearance.collision_mask = 1
	_route_clearance.transform.origin = origin + CLEARANCE_OFFSET
	_route_clearance.motion = target - origin
	var safe := get_world_3d().direct_space_state.cast_motion(_route_clearance)[0]
	var candidate := origin.lerp(target, safe)
	if safe < 1.0:
		candidate.y = _walker.call(&"route_floor", Vector2(candidate.x, candidate.z))
	_route_clearance.transform.origin = candidate + CLEARANCE_OFFSET
	_route_clearance.motion = Vector3.ZERO
	return origin if _walker.call(&"route_obstructed", _route_clearance) else candidate


func _animate(delta: float, speed: float) -> void:
	_speed = lerpf(_speed, speed, 1.0 - exp(-14.0 * delta))
	var gait := &"Idle" if _speed < 0.13 else &"Running" if _speed > 2.2 else &"Walking"
	if _player.current_animation != gait:
		_player.play(gait, 0.14)
	var rate := 1.0
	if gait != &"Idle":
		var pace := _pace * 3.6 if gait == &"Running" else _pace
		rate = clampf(_speed / pace, 0.65, 2.2)
	_player.advance(delta * rate)


func _update_leash() -> void:
	var collar := _rig.to_global(_rig.get_bone_global_pose(_neck).origin)
	_loop.global_transform = _pose.left_grip()
	var lead := _loop.global_position - collar
	lead -= lead.slide(_loop.global_basis.y.normalized()).normalized() * 0.056
	var axis := Basis(Quaternion(Vector3.UP, lead.normalized()))
	axis.y = lead
	_leash.global_transform = Transform3D(axis, collar + lead * 0.5)
