extends "res://scripts/npc/resident.gd"

const Lights := preload("res://scripts/core/traffic/broadway_signal.gd")
var path: PackedVector2Array
var lights: Lights
var waypoint := 1
var direction := 1
var pace := 1.3
var portal: WeakRef
var model_index: int
var pose_interval := 0.0
## Owns the streaming focus. Without it, the walker solves every tick.
var street: Node3D
var _elapsed := 0.0
var _distance := 0.0
var _posed_frame := -1
var _held := 0.0
var _next_solve := 0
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


func _physics_process(delta: float) -> void:
	_held += delta
	var tick := Engine.get_physics_frames()
	if tick < _next_solve and _can_glide():
		# Follow the grade. The solved vertical speed can hold a one-tick floor snap.
		var travel := Vector3(velocity.x, 0, velocity.z)
		var up := get_floor_normal()
		travel.y = -travel.dot(up) / up.y
		if not travel.is_zero_approx():
			global_position += travel * delta
		_animate(delta, Vector2(travel.x, travel.z).length())
		return
	_next_solve = tick + _solve_interval()
	var elapsed := _held
	_held = 0.0
	super(elapsed)
	if _next_solve > tick + 1 and not velocity.is_zero_approx() and _path_blocked(delta * (_next_solve - tick)):
		_next_solve = tick + 1


## Gliding skips collision, so the whole glide has to be clear first.
func _path_blocked(seconds: float) -> bool:
	var from := global_transform
	from.origin.y += 0.05
	return test_move(from, Vector3(velocity.x, 0, velocity.z).slide(get_floor_normal()) * seconds)


## Physics ticks between full steering and collision solves. The walker keeps its
## last solved velocity in between. Passing scans allow gaps of up to six ticks.
func _solve_interval() -> int:
	if not street:
		return 1
	var distance: float = street.focus.distance_to(Vector2(global_position.x, global_position.z))
	return 1 if distance < 6 else 3 if distance < 14 else 6


func _can_glide() -> bool:
	return state == State.ROUTINE and is_on_floor() and not is_on_wall() \
			and _shove.is_zero_approx() and _stagger <= 0 and _limp <= 0 \
			and absf(angle_difference(global_rotation.y, _heading)) < 0.05


func _behind_camera() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	# Nearby walkers can still cast a shadow into view.
	var away := global_position - camera.global_position
	return away.length_squared() > 144 and away.dot(camera.global_basis.z) > 1


func _animate(_delta: float, speed: float) -> void:
	# A solve covers several ticks, but the glides between already posed theirs.
	var delta := get_physics_process_delta_time()
	_elapsed += delta
	_distance += speed * delta
	# Catch-up ticks share one drawn frame, so only the first needs a pose.
	var frame := Engine.get_process_frames()
	if state == State.ROUTINE and (frame == _posed_frame or _elapsed < pose_interval
			or (_elapsed < 0.11 and _behind_camera())):
		return
	_posed_frame = frame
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


func waiting_at_curb() -> bool:
	return state == State.ROUTINE and _waiting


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
