extends Node
## Character bodies have effectively infinite mass in Jolt. Resolve only the
## resident/chassis pair before the solver can pin a moving EV against a walker.

const Resident := preload("res://scripts/npc/resident.gd")
const EV := preload("res://scenes/vehicles/hover_car.gd")
const PERSON_MASS := 75.0

@onready var car: EV = get_parent()
@onready var body: CollisionShape3D = car.get_node("Body")
var _query := PhysicsShapeQueryParameters3D.new()
var _passing: Array[Resident] = []


func _ready() -> void:
	process_physics_priority = 10
	_query.shape = body.shape
	_query.collision_mask = 8


func _physics_process(delta: float) -> void:
	_release_clear_pairs()
	var motion := car.linear_velocity
	var push := motion.slide(Vector3.UP).limit_length(12.0)
	if car.freeze or push.length() < 0.05:
		return
	# Jolt rotates about the center of mass before sweeping the chassis.
	var pose := car.global_transform
	var turn := car.angular_velocity
	if not turn.is_zero_approx():
		pose.basis = pose.basis.rotated(turn.normalized(), turn.length() * delta)
		pose.origin = car.to_global(car.center_of_mass) - pose.basis * car.center_of_mass
	var start := pose * body.transform
	_query.transform = start.translated(motion * delta)
	var space := car.get_world_3d().direct_space_state
	var hits := space.intersect_shape(_query)
	if hits.is_empty() or not hits.any(_new_contact):
		return
	var travel := _reachable_fraction(space, start, motion * delta)
	if travel < 1.0:
		_query.transform = start.translated(motion * delta * travel)
		hits = space.intersect_shape(_query)
	for hit in hits:
		if not _new_contact(hit):
			continue
		var person := hit.collider as Resident
		car.add_collision_exception_with(person)
		_passing.append(person)
		person.tree_exiting.connect(_release.bind(person))
		var side := car.global_basis.x.slide(Vector3.UP).normalized()
		if side.dot(person.global_position - car.global_position) < 0:
			side = -side
		car.apply_central_impulse(-push * PERSON_MASS)
		person.vehicle_impact(side, push, car.driver)


func _new_contact(hit: Dictionary) -> bool:
	return hit.collider is Resident and hit.collider not in _passing


func _reachable_fraction(space: PhysicsDirectSpaceState3D, start: Transform3D, step: Vector3) -> float:
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = body.shape
	sweep.transform = start
	sweep.collision_mask = car.collision_mask & ~8
	var exclude: Array[RID] = [car.get_rid()]
	sweep.exclude = exclude
	# cast_motion skips initial overlaps. Check each obstacle's own normal:
	# contact point pairs can follow the angled chassis instead of the wall.
	var overlap := space.get_rest_info(sweep)
	while not overlap.is_empty():
		if step.dot(overlap.normal) < 0:
			return 0.0
		exclude.append(overlap.rid)
		sweep.exclude = exclude
		overlap = space.get_rest_info(sweep)
	sweep.exclude = [car.get_rid()]
	sweep.motion = step
	return space.cast_motion(sweep)[0]


func _release_clear_pairs() -> void:
	for i in range(_passing.size() - 1, -1, -1):
		var person := _passing[i]
		var offset := body.to_local(person.global_position + Vector3.UP * 0.8).abs()
		var gap := offset - (body.shape as BoxShape3D).size * 0.5
		if gap.x > 0.45 or gap.z > 0.45 or gap.y > 1.2:
			_release(person)


func _release(person: Resident) -> void:
	person.tree_exiting.disconnect(_release.bind(person))
	car.remove_collision_exception_with(person)
	_passing.erase(person)


func _exit_tree() -> void:
	while not _passing.is_empty():
		_release(_passing.back())
