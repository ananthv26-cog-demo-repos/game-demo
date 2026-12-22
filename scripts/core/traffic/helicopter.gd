extends Node3D
## One ambient flight at a time. Pick a crossing near the viewer, then fly it in
## world space even if the player turns away, changes vehicles or leaves town.

const AIRCRAFT := preload("res://assets/models/vehicles/kestrel.glb")
const HALF_RUN := 640.0
const RISE := 0.00009
const BRIDGE := Rect2(-7560, -4120, 380, 2840)
const COIT := Vector2(-981, -875)
const FERRY := Vector2(101, -107)
const BAY_WALK := preload("res://scenes/world/city_data.gd").BAY_WALK
const QUIET_RADIUS := 250.0

var _rng := RandomNumberGenerator.new()
var _wait := _rng.randf_range(3.0, 7.0)
var _center: Vector2
var _course: Vector2
var _bend: float
var _altitude: float
var _speed: float
var _elapsed: float
@onready var _world := get_parent()
@onready var _model := AIRCRAFT.instantiate() as Node3D
@onready var _parts := _model.get_node("Kestrel").get_children()
@onready var _main := _model.get_node("Kestrel/MainRotor") as MeshInstance3D
@onready var _tail := _model.get_node("Kestrel/TailRotor") as MeshInstance3D
@onready var _beacon := _model.get_node("Kestrel/Beacon") as MeshInstance3D
@onready var _sound := AudioStreamPlayer3D.new()


func _ready() -> void:
	# This moves every rendered frame, so it needs no smoothing between physics ticks.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	hide()
	add_child(_model)
	_sound.stream = preload("res://assets/audio/kestrel.ogg")
	_sound.unit_size = 36.0
	_sound.max_distance = 625.0
	_sound.max_db = -5.0
	_sound.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	add_child(_sound)


func _process(delta: float) -> void:
	if not visible:
		_wait -= delta
		# Let an existing pass finish, but don't schedule a flyover of Bay Walk.
		if _wait > 0.0 or _world.focus.distance_to(BAY_WALK) < QUIET_RADIUS:
			return
		var camera := get_viewport().get_camera_3d()
		if not camera:
			return
		var forward := -camera.global_basis.z
		_start(Vector2(forward.x, forward.z).normalized())
		if not visible:
			return
	_elapsed += delta
	var distance := _elapsed * _speed - HALF_RUN
	if distance >= HALF_RUN:
		_sound.stop()
		hide()
		_wait = _rng.randf_range(80.0, 160.0)
		return
	_fly(distance)


func _start(forward: Vector2) -> void:
	if forward.is_zero_approx():
		forward = Vector2.UP
	_speed = _rng.randf_range(39.0, 51.0)
	_bend = _rng.randf_range(-0.00023, 0.00023)
	var offset := _rng.randf_range(154.0, 187.0) if _elapsed == 0.0 else _rng.randf_range(65.0, 210.0)
	_center = _world.focus + forward * offset
	_course = forward.orthogonal().rotated(_rng.randf_range(-0.32, 0.32))
	if _rng.randf() < 0.5:
		_course = -_course
	# Reject crossing passes from adjacent blocks. Allow half a sample
	# interval plus the bend between samples.
	for d in range(-int(HALF_RUN), int(HALF_RUN) + 1, 16):
		if _track(d).distance_to(BAY_WALK) < QUIET_RADIUS + 9.0:
			_wait = 10.0
			return
	_altitude = _clearance()
	# Keep waterfront traffic over the piers rather than above the FiDi spires.
	if _altitude > 300.0 and _world.focus.distance_to(FERRY) < 380.0:
		_center = FERRY + Vector2(156, -76)
		_course = Vector2(0.6, 0.8) if _course.y >= 0.0 else Vector2(-0.6, -0.8)
		_altitude = _clearance()
	_avoid_towers()
	_altitude += _rng.randf_range(0.0, 12.0)
	_elapsed = 0.0
	show()
	_fly(-HALF_RUN)
	_sound.play()


func _track(distance: float) -> Vector2:
	return _center + _course * distance + _course.orthogonal() * (_bend * distance * distance)


func _avoid_towers() -> void:
	# In course space z is distance along the pass and x is lateral drift.
	var side := _course.orthogonal()
	var axes := Basis(Vector3(side.x, 0, side.y), Vector3.UP, Vector3(_course.x, 0, _course.y))
	var frame := Transform3D(axes, Vector3(_center.x, 0, _center.y))
	var to_course: Transform3D = (_world.global_transform * frame).affine_inverse()
	var blocked: Array[Vector2] = []
	var ceiling := -INF
	var towers := _world.get_node("Supertalls") as Node3D
	for mesh: MeshInstance3D in towers.find_children("*", "MeshInstance3D", true, false):
		# Include visual trim and spires, the 11 m swept aircraft and 5 m stand-off.
		var box := (to_course * mesh.global_transform * mesh.get_aabb()).grow(16.0)
		var lo := maxf(box.position.z, -HALF_RUN)
		var hi := minf(box.end.z, HALF_RUN)
		if lo > hi:
			continue
		# Bound the parabola over the whole tower depth, including its vertex.
		var nearest := clampf(0.0, lo, hi)
		var a := _bend * nearest * nearest
		var b := _bend * maxf(lo * lo, hi * hi)
		var interval := Vector2(box.position.x - maxf(a, b), box.end.x - minf(a, b))
		blocked.append(interval)
		if interval.x <= 0 and interval.y >= 0:
			ceiling = maxf(ceiling, box.end.y)
	if ceiling <= _altitude:
		return
	# Try the nearest parallel lanes before resorting to a high overflight.
	for offset in range(12, 121, 12):
		for lane in [-offset, offset]:
			if not blocked.any(func(span: Vector2) -> bool: return lane >= span.x and lane <= span.y):
				_center += side * lane
				_altitude = _clearance()
				return
	_altitude = ceiling


func _clearance() -> float:
	# Check the entire arc before takeoff, including landmarks outside streamed
	# collision. The ends of the pass rise gently away from the crossing.
	var floor_y: float = _world.ground_height(_world.focus) + 38.0
	for d in range(-int(HALF_RUN), int(HALF_RUN) + 1, 16):
		var at := _track(d)
		var roof: float = _world.ground_height(at) + (62.0 if at.y > -390.0 else 45.0)
		if BRIDGE.has_point(at):
			roof = maxf(roof, 265.0)
		if at.distance_to(COIT) < 55.0 or at.distance_to(FERRY) < 65.0:
			roof += 55.0
		if at.y > -625 and at.y < 1420 and at.x > -1380 and at.x < 80 + 0.68 * at.y:
			roof = maxf(roof, 390.0)
		floor_y = maxf(floor_y, roof - RISE * d * d)
	return floor_y


func _fly(distance: float) -> void:
	var at := _track(distance)
	position = Vector3(at.x, _altitude + RISE * distance * distance, at.y)
	var tangent := _course + _course.orthogonal() * (2.0 * _bend * distance)
	basis = Basis.looking_at(Vector3(tangent.x, 2.0 * RISE * distance, tangent.y))
	rotate_object_local(Vector3.RIGHT, -0.057)
	rotate_object_local(Vector3.BACK, atan(2.0 * _bend * _speed * _speed / 9.81))
	_main.rotation.y = TAU * 4.875 * _elapsed
	_tail.rotation.x = TAU * 23.625 * _elapsed
	var phase := fmod(_elapsed, 1.4)
	_beacon.visible = phase < 0.09 or (phase > 0.21 and phase < 0.3)
	var fade := smoothstep(0.0, 95.0, HALF_RUN - absf(distance))
	for mesh: MeshInstance3D in _parts:
		mesh.transparency = 1.0 - fade
	_sound.volume_db = linear_to_db(maxf(fade, 0.0001))
