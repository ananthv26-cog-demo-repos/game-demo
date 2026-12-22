extends RefCounted
## Bias a routine walk around people, without changing the destination.

const SPACE := 0.90
const LOOKAHEAD := 2.9

var _nearby := PhysicsShapeQueryParameters3D.new()
var _next_scan := 0
var _desired := 0.0
var _side := 0.0
var glance := 0.0


func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = LOOKAHEAD
	_nearby.shape = sphere
	_nearby.collision_mask = 2 | 8


func steer(body: CharacterBody3D, offset: Vector3, speed: float) -> Vector3:
	var forward := offset.normalized()
	var right := forward.cross(Vector3.UP)
	var tick := Engine.get_physics_frames()
	if tick >= _next_scan:
		if tick > _next_scan:
			_side = 0.0
			glance = 0.0
		_desired = _avoid(body, forward, right, offset.length(), speed)
		_next_scan = tick + 6
	var delta := body.get_physics_process_delta_time()
	_side = move_toward(_side, _desired, 1.8 * delta)
	glance = lerpf(glance, clampf(_side, -0.4, 0.4), 1.0 - exp(-7.0 * delta))
	return (forward + right * _side).normalized()


func _avoid(body: CharacterBody3D, forward: Vector3, right: Vector3, distance: float, speed: float) -> float:
	var origin := body.global_position
	var space := body.get_world_3d().direct_space_state
	_nearby.transform = Transform3D(Basis.IDENTITY, origin + Vector3.UP)
	var closest := minf(LOOKAHEAD, distance)
	var steer_by := 0.0
	var target := RID()
	for hit in space.intersect_shape(_nearby, 16):
		var other := hit.collider as CharacterBody3D
		if not other or other == body or not (other.is_in_group(&"npc") or other.is_in_group(&"player")):
			continue
		var gap := other.global_position - origin
		var ahead := gap.dot(forward)
		var closing := speed - other.velocity.dot(forward)
		if absf(gap.y) > 0.7 or ahead <= 0 or ahead >= closest or closing <= 0.05:
			continue
		var lateral := gap.dot(right)
		if absf(lateral) >= SPACE or ahead > closing * 2.2 + SPACE:
			continue
		# Each person keeps to their own right on a head-on approach.
		var side := -1.0 if lateral > 0.08 else 1.0
		if absf(lateral) <= 0.08 and absf(_side) > 0.05:
			side = signf(_side)
		closest = ahead
		target = other.get_rid()
		steer_by = side * minf((SPACE + side * lateral) / maxf(0.4, ahead), 0.68)
	if is_zero_approx(steer_by):
		return 0.0
	var step := forward * minf(closest, 1.0) + right * signf(steer_by) * 0.55
	# Sweep the actual body above the pavement, ignoring only the person we're passing.
	var sweep := PhysicsShapeQueryParameters3D.new()
	var owner := body.get_shape_owners()[0]
	sweep.shape = body.shape_owner_get_shape(owner, 0)
	sweep.transform = body.global_transform * body.shape_owner_get_transform(owner)
	sweep.transform.origin.y += 0.35
	sweep.collision_mask = body.collision_mask
	sweep.exclude = [body.get_rid(), target]
	if _clear(space, origin, step, sweep):
		return steer_by
	# Choose the open side before committing to a pass next to a wall or drop.
	if absf(_side) < 0.05 and _clear(space, origin, step.bounce(right), sweep):
		return -steer_by
	return 0.0


func _clear(space: PhysicsDirectSpaceState3D, origin: Vector3, step: Vector3,
		sweep: PhysicsShapeQueryParameters3D) -> bool:
	var probe := origin + step + Vector3.UP * 0.35
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			probe, probe + Vector3.DOWN * 0.65, 1))
	if floor_hit.is_empty() or floor_hit.normal.y < 0.85:
		return false
	sweep.motion = step
	return space.cast_motion(sweep)[0] >= 1.0
