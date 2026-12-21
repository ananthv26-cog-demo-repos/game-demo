extends RefCounted

const REACH := 0.6
const STANDOFF := 0.4
const SPEED := 2.35

var normal := Vector3.ZERO
var mantle := 0.0
var _landing := Vector3.INF


func release() -> void:
	normal = Vector3.ZERO
	mantle = 0.0
	_landing = Vector3.INF


func _surface(space: PhysicsDirectSpaceState3D, origin: Vector3, motion: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + motion, 1)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider is AnimatableBody3D:
		return {}
	return hit


func _wall(space: PhysicsDirectSpaceState3D, origin: Vector3, inward: Vector3) -> Dictionary:
	var hit := _surface(space, origin, inward * REACH)
	if hit.is_empty() or absf(hit.normal.y) > 0.025 or hit.normal.dot(inward) > -0.8:
		return {}
	return hit


func step(body: CharacterBody3D, input: Vector2, approach: Vector3) -> bool:
	var space := body.get_world_3d().direct_space_state
	var feet := body.global_position
	if _landing.is_finite():
		# Finish the pull-over in wall space even if the camera orbits away.
		if (_landing - feet).dot(normal) >= 0 or body.is_on_wall():
			return false
		body.velocity = -normal * SPEED
		return true
	var chest := feet + Vector3.UP * 1.35
	if normal.is_zero_approx():
		if input.y > -0.5:
			return false
		var face := _wall(space, chest, approach.normalized())
		if face.is_empty():
			return false
		var outward := Vector3(face.normal.x, 0, face.normal.z).normalized()
		# Both hands need a hold. A lamp post isn't a facade.
		var span := Vector3.UP.cross(outward) * 0.24
		if _wall(space, chest + span, -outward).is_empty() or _wall(space, chest - span, -outward).is_empty():
			return false
		normal = outward

	var right := Vector3.UP.cross(normal)
	var support := _wall(space, chest, -normal)
	var motion := right * input.x - Vector3.UP * input.y
	mantle = 0.0
	if support.is_empty():
		# Keep the feet on the wall until the capsule clears a walkable roof.
		var above := chest + Vector3.UP * 0.08 - normal * 0.84
		var roof := _surface(space, above, Vector3.DOWN * 1.65)
		if roof.is_empty() or roof.normal.y < cos(body.floor_max_angle):
			return false
		var clearance: float = feet.y - roof.position.y
		mantle = smoothstep(-1.35, -0.1, clearance)
		if clearance >= 0.08 and input.y < 0:
			_landing = roof.position
			body.velocity = -normal * SPEED
			return true
		if clearance < -0.06 and _wall(space, feet + Vector3.UP * 0.05, -normal).is_empty():
			return false
		motion = Vector3.DOWN * input.y * (1 - 0.35 * mantle)
	else:
		if input.x != 0 and _wall(space, chest + right * signf(input.x) * 0.28, -normal).is_empty():
			motion -= right * input.x
		var gap: float = normal.dot(feet - support.position)
		motion += normal * clampf((STANDOFF - gap) * 8, -1, 1)
	body.rotation.y = atan2(normal.x, normal.z)
	body.velocity = motion * SPEED
	return true
