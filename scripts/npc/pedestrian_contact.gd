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
	if hits.is_empty():
		return
	# A barrier can stop the chassis before it reaches the predicted contact.
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = body.shape
	sweep.transform = start
	sweep.collision_mask = car.collision_mask & ~8
	sweep.exclude = [car.get_rid()]
	# cast_motion ignores initial overlaps, including a corner rotated into a wall.
	var contacts := space.collide_shape(sweep)
	sweep.motion = motion * delta
	var travel := space.cast_motion(sweep)[0]
	for i in range(0, contacts.size(), 2):
		if sweep.motion.dot(contacts[i + 1] - contacts[i]) < 0:
			travel = 0.0
			break
	if travel < 1.0:
		_query.transform = start.translated(sweep.motion * travel)
		hits = space.intersect_shape(_query)
	for hit in hits:
		var person := hit.collider as Resident
		if not person or person in _passing:
			continue
		car.add_collision_exception_with(person)
		_passing.append(person)
		person.tree_exiting.connect(_release.bind(person))
		var side := car.global_basis.x.slide(Vector3.UP).normalized()
		if side.dot(person.global_position - car.global_position) < 0:
			side = -side
		car.apply_central_impulse(-push * PERSON_MASS)
		person.vehicle_impact(side, push, car.driver)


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
