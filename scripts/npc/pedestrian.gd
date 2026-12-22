extends "res://scripts/npc/resident.gd"

const Lights := preload("res://scripts/core/traffic/broadway_signal.gd")
const Terrain := preload("res://scenes/world/terrain.gd")
const NEAR_RANGE_SQ := 38.0 * 38.0
const MOTION_TICKS := 3
var path: PackedVector2Array
var lights: Lights
var waypoint := 1
var direction := 1
var pace := 1.3
var portal: WeakRef
var model_index: int
var pose_interval := 0.0
var motion_phase := 0
var ground_height: Callable
var route_motion := false
var _elapsed := 0.0
var _distance := 0.0
var _distant := false
var _pending_motion := 0.0
var _ground_offset := 0.0
var _route_clearance := PhysicsShapeQueryParameters3D.new()
var _shadows: Dictionary[MeshInstance3D, int] = {}
var _waiting := false


func social_anchor() -> Node3D:
	return portal.get_ref() if portal else null


func available_for_chat(player: Node3D) -> bool:
	# Don't stop in the roadway for a greeting.
	return (path.size() != 4 or _waiting or waypoint in [0, 3]) and super.available_for_chat(player)


func check_pavement() -> void:
	# Raised sidewalks can stream in after walkers have landed on the terrain below.
	if state != State.ROUTINE or portal:
		return
	var pos := global_position
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.75, pos + Vector3.UP * 0.08, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.85:
		return
	var landing := global_transform
	landing.origin = hit.position + Vector3.UP * 0.05
	if not test_move(landing, Vector3.ZERO, null, safe_margin, true):
		global_transform = landing
		velocity.y = 0.0


func _ready() -> void:
	super._ready()
	for child in get_children():
		if child is CollisionShape3D:
			_route_clearance.shape = child.shape
			break
	_route_clearance.collision_mask = 1
func update_distance(distance_sq: float) -> void:
	if _distant == (distance_sq > NEAR_RANGE_SQ):
		return
	_distant = not _distant
	if _distant:
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			_shadows[mesh] = mesh.cast_shadow
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		for mesh in _shadows:
			mesh.cast_shadow = _shadows[mesh]
		_shadows.clear()


func _physics_process(delta: float) -> void:
	if not _can_follow_route() or (not route_motion and not _anchor_route()):
		route_motion = false
		_pending_motion = 0.0
		super._physics_process(delta)
		return
	_pending_motion += delta
	if Engine.get_physics_frames() % MOTION_TICKS != motion_phase:
		motion_step_delta = 0.0
		return
	_follow_route(_pending_motion)
	_pending_motion = 0.0


func _can_follow_route() -> bool:
	if not _distant or state != State.ROUTINE or portal or path.size() != 2 or _waiting or not _shove.is_zero_approx() or not ground_height.is_valid():
		return false
	return _limp <= 0 and _stagger <= 0


func _anchor_route() -> bool:
	if not is_on_floor():
		return false
	var here := Vector2(global_position.x, global_position.z)
	var closest := Geometry2D.get_closest_point_to_segment(here, path[0], path[1])
	if here.distance_squared_to(closest) >= 0.36:
		return false
	_ground_offset = global_position.y - float(ground_height.call(here))
	route_motion = absf(_ground_offset) < 0.25 and not _route_blocked(global_position)
	return route_motion


func route_floor(xz: Vector2) -> float:
	return float(ground_height.call(xz)) + _ground_offset


func route_obstructed(query: PhysicsShapeQueryParameters3D) -> bool:
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if not hit.collider is Terrain.Tile:
			return true
	return false


func _route_blocked(at: Vector3) -> bool:
	_route_clearance.transform.origin = at + Vector3.UP * (_route_clearance.shape.height * 0.5)
	return route_obstructed(_route_clearance)


func _follow_route(delta: float) -> void:
	motion_step_delta = delta
	velocity = _routine(delta)
	if not velocity.is_zero_approx():
		var here := Vector2(global_position.x, global_position.z)
		var next := here.move_toward(path[waypoint], velocity.length() * delta)
		var target := Vector3(next.x, route_floor(next), next.y)
		if test_move(global_transform, target - global_position) or _route_blocked(target):
			_blocked()
			velocity = Vector3.ZERO
			if _route_blocked(global_position):
				route_motion = false
		else:
			_face(velocity)
			global_position = target
	global_rotation.y = rotate_toward(global_rotation.y, _heading, delta * 6.0)
	_animate(delta, velocity.length())


func _animate(delta: float, speed: float) -> void:
	_elapsed += delta
	_distance += speed * delta
	if state == State.ROUTINE and _elapsed < (maxf(pose_interval, 0.12) if route_motion else pose_interval):
		return
	_visual.animate(_elapsed, _distance / _elapsed, speaking(), state == State.WARN)
	_elapsed = 0.0
	_distance = 0.0


func is_crossing() -> bool:
	return not _waiting and path.size() == 4 and ((waypoint == 2 and direction == 1)
			or (waypoint == 1 and direction == -1))


func _routine(delta: float) -> Vector3:
	_pause -= delta
	if _pause > 0:
		return Vector3.ZERO
	if portal:
		_pause = _rng.randf_range(1.6, 4.2)
		_heading = _facing + _rng.randf_range(-0.35, 0.35)
		return Vector3.ZERO
	var here := Vector2(global_position.x, global_position.z)
	var gap := path[waypoint] - here
	if _waiting:
		var parallel := absf(path[1].direction_to(path[2]).x) > 0.9
		if (lights and not lights.walk(parallel)) or not _safe_to_cross():
			_pause = 0.32
			return Vector3.ZERO
		_waiting = false
		if lights:
			lights.crossing_now.append(self)
	if gap.length() < 0.15:
		if waypoint == 0 or waypoint == path.size() - 1:
			direction = -direction
			_pause = _rng.randf_range(1.0, 3.4)
			_heading += direction * 1.1
		elif waypoint + direction in [1, 2]:
			_waiting = true
			_pause = _rng.randf_range(0.9, 2.1)
			var crossing := path[waypoint + direction] - here
			_heading = atan2(-crossing.x, -crossing.y) + 0.8 * direction
		waypoint += direction
		return Vector3.ZERO
	# Stay in the marked crossing even when someone is coming the other way.
	return _approach(Vector3(gap.x, 0, gap.y), pace, path.size() == 2)


func _blocked() -> void:
	if portal:
		return
	direction = -direction
	waypoint += direction
	_waiting = false
	_pause = 0.45


func _safe_to_cross() -> bool:
	var center := (path[1] + path[2]) * 0.5
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 36.0
	query.shape = sphere
	query.transform.origin = Vector3(center.x, global_position.y, center.y)
	query.collision_mask = 4 | 8
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 64):
		var car := hit.collider as PhysicsBody3D
		if not car or car.is_in_group(&"npc"):
			continue
		var pos := Vector2(car.global_position.x, car.global_position.z)
		var velocity_3d := Vector3.ZERO
		if car is RigidBody3D:
			velocity_3d = car.linear_velocity
		elif car is CharacterBody3D:
			velocity_3d = car.velocity
			if car.get("speed") != null:
				velocity_3d = -car.global_basis.z * car.get("speed")
		if velocity_3d.length_squared() < 0.01:
			if pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, path[1], path[2])) < 3.0:
				return false
			continue
		var future := pos + Vector2(velocity_3d.x, velocity_3d.z) * 3.0
		var near := Geometry2D.get_closest_points_between_segments(pos, future, path[1], path[2])
		if near[0].distance_to(near[1]) < 3.0:
			return false
	return true
