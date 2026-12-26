extends RefCounted
## Bias a routine walk around people, without changing the destination.

const SPACE := 0.90
const LOOKAHEAD := 2.9
const CROSSING_SECONDS := 0.8
const WALK_ACCELERATION := 5.5
const SCAN_TICKS := 6

var _nearby := PhysicsShapeQueryParameters3D.new()
var _next_scan := 0
var _last_tick := 0
var _desired := 0.0
var _side := 0.0
var _target := RID()
var _waiting := false
var _curb := Plane()
var glance := 0.0


func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = LOOKAHEAD
	_nearby.shape = sphere
	_nearby.collision_mask = 2 | 8


func set_sidewalk(path: PackedVector2Array, streets: Array[PackedVector2Array]) -> void:
	# Street paint shares a continuous terrain collider with the sidewalk.
	# Match the straight block used by bake_walks and reserve the widest
	# painted half-road (6.05 m in bake_markings) plus a shoulder.
	var center := (path[0] + path[1]) * 0.5
	var along := path[0].direction_to(path[1])
	var nearest := 9.0
	for street in streets:
		var direction := street[0].direction_to(street[-1])
		if absf(direction.dot(along)) < 0.999:
			continue
		var road := Geometry2D.get_closest_point_to_segment(center, street[0], street[-1])
		var gap := center.distance_to(road)
		if gap < 5.0 or gap >= nearest:
			continue
		nearest = gap
		var outward := road.direction_to(center)
		var limit := road + outward * 6.35
		_curb = Plane(Vector3(outward.x, 0, outward.y), Vector3(limit.x, 0, limit.y))


func steer(body: CharacterBody3D, offset: Vector3, speed: float) -> Vector3:
	var forward := offset.normalized()
	var right := forward.cross(Vector3.UP)
	var tick := Engine.get_physics_frames()
	if tick >= _next_scan:
		if tick > _next_scan + SCAN_TICKS:
			_target = RID()
			_side = 0.0
			glance = 0.0
		_waiting = false
		_desired = _avoid(body, forward, right, offset.length(), speed)
		_next_scan = tick + SCAN_TICKS
	# Distant walkers steer every few ticks. A longer gap is a pause, not a step.
	var gap := tick - _last_tick
	_last_tick = tick
	var delta := body.get_physics_process_delta_time() * (gap if gap <= SCAN_TICKS else 1)
	_side = move_toward(_side, _desired, maxf(1.8, absf(_desired) * 5.0) * delta)
	glance = lerpf(glance, clampf(_side, -0.4, 0.4), 1.0 - exp(-7.0 * delta))
	if _waiting:
		return Vector3.ZERO
	return forward * cos(_side) + right * sin(_side)


func _avoid(body: CharacterBody3D, forward: Vector3, right: Vector3, distance: float, speed: float) -> float:
	var origin := body.global_position
	var space := body.get_world_3d().direct_space_state
	_nearby.transform = Transform3D(Basis.IDENTITY, origin + Vector3.UP)
	var horizon := minf(LOOKAHEAD, distance)
	var closest := horizon
	var across := 0.0
	var oncoming := false
	var target := RID()
	for hit in space.intersect_shape(_nearby, 16):
		var other := hit.collider as CharacterBody3D
		if not other or other == body or not (other.is_in_group(&"npc") or other.is_in_group(&"player")):
			continue
		var gap := other.global_position - origin
		var ahead := gap.dot(forward)
		var along := other.velocity.dot(forward)
		var closing := speed - along
		if absf(gap.y) > 0.7 or ahead <= 0 or ahead >= horizon or closing <= 0.05:
			continue
		var lateral := gap.dot(right)
		# Passing on the open side can cut off a player crossing the sidewalk.
		var crossing := other.velocity.dot(right)
		if other.is_in_group(&"player") and absf(crossing) > maxf(0.5, absf(along)):
			var separation := Vector2(ahead, lateral)
			# Use average speed over the lookahead, including the ramp from rest.
			var deficit := speed - clampf(body.velocity.dot(forward), 0.0, speed)
			var ramp := minf(CROSSING_SECONDS, deficit / WALK_ACCELERATION)
			var lost_distance := ramp * (deficit - 0.5 * WALK_ACCELERATION * ramp)
			var moving := Vector2(lost_distance / CROSSING_SECONDS - closing, crossing)
			var standing := Vector2(along, crossing)
			# Only yield for imminent conflicts, but compare both paths through the crossing.
			var nearest := Geometry2D.get_closest_point_to_segment(
					Vector2.ZERO, separation, separation + moving * CROSSING_SECONDS)
			if nearest.length_squared() < SPACE * SPACE and (
					_clearance_squared(separation, moving) < _clearance_squared(separation, standing)):
				_waiting = true
				_target = RID()
				return 0.0
			continue
		if ahead >= closest or absf(lateral) >= SPACE or ahead > closing * 2.2 + SPACE:
			continue
		across = lateral
		oncoming = other.is_in_group(&"npc") and along < -0.1
		closest = ahead
		target = other.get_rid()
	if not target.is_valid():
		_target = RID()
		return 0.0
	# Sweep the actual body above the pavement, ignoring only the person we're passing.
	var sweep := PhysicsShapeQueryParameters3D.new()
	var owner := body.get_shape_owners()[0]
	sweep.shape = body.shape_owner_get_shape(owner, 0)
	sweep.transform = body.global_transform * body.shape_owner_get_transform(owner)
	sweep.transform.origin.y += 0.35
	sweep.collision_mask = body.collision_mask
	sweep.exclude = [body.get_rid(), target]
	# Commit to a side for one person, not the next person in the crowd.
	var preferred := -1.0 if across > 0.08 else 1.0
	if target == _target and absf(_desired) > 0.05:
		preferred = signf(_desired)
	_target = target
	for side: float in [preferred, -preferred]:
		# Let the approaching walker take the open lane rather than both moving into it.
		if oncoming and side != preferred:
			break
		var shift := side * SPACE + across
		var landing := origin + forward * closest + right * shift
		if _curb.normal != Vector3.ZERO and _curb.distance_to(landing) < 0:
			continue
		var angle := atan2(shift, maxf(0.4, closest - 0.28))
		if side * across > 0.0:
			# Aim tangent to the person's clearance circle when crossing their line.
			var distance_to_person := Vector2(closest, across).length()
			var tangent := asin(minf(1.0, SPACE / distance_to_person))
			angle = side * minf(1.45, tangent + atan2(absf(across), closest))
		var step := forward * minf(closest, 1.0) + right * clampf(shift, -0.55, 0.55)
		if not _clear(space, origin, step, sweep):
			continue
		# A tight turn can cut across a corner inside the wider lane probe.
		if absf(angle) > forward.angle_to(step):
			var turn := forward * cos(angle) + right * sin(angle)
			if not _clear(space, origin, turn * step.length(), sweep):
				continue
		return angle
	# Approach the gap before yielding so a narrow stretch can open up.
	_waiting = closest < 1.95 and absf(across) < (0.65 if oncoming else 0.78)
	return 0.0


func _clearance_squared(gap: Vector2, relative_velocity: Vector2) -> float:
	var time := maxf(0.0, -gap.dot(relative_velocity) / relative_velocity.length_squared())
	return (gap + relative_velocity * time).length_squared()


func _clear(space: PhysicsDirectSpaceState3D, origin: Vector3, step: Vector3,
		sweep: PhysicsShapeQueryParameters3D) -> bool:
	var probe := origin + step + Vector3.UP * 0.35
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			probe, probe + Vector3.DOWN * 0.65, 1))
	if floor_hit.is_empty() or floor_hit.normal.y < 0.85:
		return false
	var change: Vector3 = floor_hit.position - origin
	if change.y < -0.09 and change.dot(floor_hit.normal) < -0.09:
		return false
	sweep.motion = step
	return space.cast_motion(sweep)[0] >= 1.0
