extends RefCounted
## Longitudinal control for input-only EV route replays. Steering stays with the route.

const LOOKAHEAD := 42.0
const GAP := 3.0
const DECELERATION := 4.0 # Leave headroom for the wet downhill approach.

var clearance := LOOKAHEAD
var yielding := false
var _sweep := PhysicsShapeQueryParameters3D.new()
var _body: CollisionShape3D


func _init(car: RigidBody3D) -> void:
	_body = car.get_node("Body")
	var front := _body.shape.duplicate() as BoxShape3D
	front.size.z *= 0.5
	_sweep.shape = front
	_sweep.collision_mask = 8 # Traffic and residents
	_sweep.margin = 0.12


func pedal(car: RigidBody3D, requested: float) -> float:
	var space := car.get_world_3d().direct_space_state
	# Sweep only the front half; a car touching the rear shouldn't prevent departure.
	_sweep.transform = _body.global_transform.translated_local(Vector3.FORWARD * _sweep.shape.size.z * 0.5)
	_sweep.motion = -car.global_basis.z * LOOKAHEAD
	clearance = space.cast_motion(_sweep)[0] * LOOKAHEAD
	# A sweep skips initial overlaps, including bumpers already in contact.
	_sweep.motion = Vector3.ZERO
	if not space.intersect_shape(_sweep, 1).is_empty():
		clearance = 0.0
	var room := maxf(0.0, clearance - GAP)
	# Don't count a queue or a slow departure toward a replay's reverse-retry timer.
	yielding = room < 2.0
	var target := minf(requested, minf(room, sqrt(2.0 * DECELERATION * room)))
	var speed := -car.global_basis.z.dot(car.linear_velocity)
	if speed < -0.6:
		return 1.0
	# Release after braking out of reverse. A held W is still a brake.
	if car.brake and car.throttle > 0:
		return 0.0
	if target < 0.45:
		return -1.0 if speed > 0.65 else 0.0
	var demand := 0.16 + (target - speed) * 0.35
	return clampf(demand, -1.0 if speed > 0.65 else 0.0, 1.0)
