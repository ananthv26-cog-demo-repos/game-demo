extends "res://scenes/vehicles/ev_dynamics.gd"

signal door_used(side: float, entering: bool)

const PlayerRig := preload("res://scenes/player/rig.gd")
const Motorist := preload("res://scenes/vehicles/motorist.gd")

@export var owned := false
var driver: CharacterBody3D
var _occupant: PlayerRig
var _return_camera: Camera3D
var _layers: Vector2i
var _use := false
var _stopping := false
var _backing := false
var _last_speed := 0.0
var vehicle_label := ""
var traffic_source: CharacterBody3D
@onready var prompt: Label = $HUD/Door

signal stolen


func _ready() -> void:
	super()
	const AUDIO := "res://scripts/audio/vehicle_audio.gd"
	if ResourceLoader.exists(AUDIO):
		add_child(load(AUDIO).new())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("enter_exit_vehicle") and (driver or prompt.visible):
		_use = true
		get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if is_instance_valid(driver):
		driver.global_position = global_position
		if _occupant:
			_occupant.steering_grip.steer(steering_angle)
		_controls()
		if _use and linear_velocity.length() < 0.75 and global_basis.y.y > 0.7:
			for side in [-1.0, 1.0]:
				var landing := door_landing(global_transform, side, driver, get_rid())
				if landing.is_finite():
					door_used.emit(side, false)
					_release(landing, true)
					break
	else:
		var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
		prompt.visible = can_enter(player)
		if prompt.visible:
			prompt.text = "F   Enter" if owned else "F   Steal"
			if vehicle_label:
				prompt.text += " " + vehicle_label
			var motorist := _motorist()
			if motorist:
				prompt.text += "  ·  Driver asleep" if motorist.asleep else "  ·  Occupied"
			if _use:
				_enter(player)
	_use = false


func can_enter(player: CharacterBody3D) -> bool:
	if traffic_source and (traffic_source.speed > 0.1 or not traffic_source.is_inside_tree()):
		return false
	if not player or driver or player.has_meta("active_vehicle") or not player.is_visible_in_tree():
		return false
	if linear_velocity.length() > 0.75 or global_basis.y.y < 0.7:
		return false
	if "controls_enabled" in player and not player.controls_enabled:
		return false
	if player.has_method("is_swimming") and player.is_swimming():
		return false
	var at := to_local(player.global_position)
	if absf(at.x) < 1.0 or Vector3(absf(at.x), at.y, at.z).distance_to(Vector3(1.08, 0, 0)) > 1.28:
		return false
	if not owned:
		for other in get_tree().get_nodes_in_group(&"vehicle"):
			if other.get_script() == get_script() and other.owned and other.can_enter(player):
				return false
	if freeze and _embedded_in_traffic():
		return false
	var side := signf(at.x)
	return door_landing(global_transform, side, player, get_rid()).is_finite() \
		and _clear(global_transform, player.global_position, side, player, get_rid())


func _embedded_in_traffic() -> bool:
	# Deep overlap can push the chassis down through the road when Jolt wakes it.
	# Allow resting bumper contact, but not a vehicle parked inside another one.
	const CONTACT_SLOP := 0.05
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = $Body.shape
	query.transform = $Body.global_transform
	query.collision_mask = 4 | 8
	query.exclude = [get_rid()]
	if traffic_source:
		query.exclude = [get_rid(), traffic_source.get_rid()]
	var points := get_world_3d().direct_space_state.collide_shape(query)
	for i in range(0, points.size(), 2):
		if points[i].distance_to(points[i + 1]) > CONTACT_SLOP:
			return true
	return false


static func _clear(pose: Transform3D, feet: Vector3, side: float, player: CharacterBody3D, body: RID) -> bool:
	var latch := pose * Vector3(side * 1.05, 0.84, 0)
	var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.85, latch, 15,
		[body, player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func door_landing(pose: Transform3D, side: float, player: CharacterBody3D, body := RID()) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var step := pose * Vector3(1.79 * side, 0, 0)
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		step + Vector3.UP * 0.48, step + Vector3.DOWN * 0.65, 1))
	if ground.is_empty() or ground.normal.y < 0.74 or not _clear(pose, ground.position, side, player, body):
		return Vector3.INF
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.43
	capsule.height = 1.96
	query.shape = capsule
	query.collision_mask = 15
	query.exclude = [player.get_rid()]
	query.transform.origin = ground.position + Vector3.UP * 1.045
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	return ground.position + Vector3.UP * 0.055


func _motorist() -> Motorist:
	var seat := traffic_source as Node if traffic_source else self
	return seat.get_node_or_null("Motorist") as Motorist


func _enter(player: CharacterBody3D) -> void:
	prompt.hide()
	door_used.emit(signf(to_local(player.global_position).x), true)
	var motorist := _motorist()
	var landing := Vector3.INF
	if motorist:
		landing = door_landing(global_transform, signf(to_local(player.global_position).x), player, get_rid())
	if not owned:
		stolen.emit()
	driver = player
	_return_camera = get_viewport().get_camera_3d()
	driver.set_meta("active_vehicle", self)
	driver.set_controls_enabled(false)
	driver.velocity = Vector3.ZERO
	_layers = Vector2i(driver.collision_layer, driver.collision_mask)
	driver.collision_layer = 0
	driver.collision_mask = 0
	driver.hide()
	var rig := driver.get_node_or_null("Rig") as PlayerRig
	if rig:
		_occupant = PlayerRig.new()
		_occupant.name = "Occupant"
		_occupant.outfit_id = rig.outfit_id
		add_child(_occupant)
		# The Apex has a central driving position ahead of both passenger seats.
		_occupant.sit_at_wheel(Vector3(0, 0.46, -0.52), steering_angle)
		_occupant.reset_physics_interpolation()
	freeze = false
	sleeping = false
	$Chase.follow()
	if not owned:
		owned = true
		_alarm()
		# Witness the driver at the door, not a point hidden inside the bodywork.
		get_tree().call_group(&"wanted", &"report_crime", &"vehicle_theft", driver.global_position, motorist != null)
		get_tree().call_group(&"npc", &"notice", &"vehicle_theft", driver.global_position, driver)
		if motorist:
			motorist.displace(player, self, landing)


func _alarm() -> void:
	var horn := AudioStreamPlayer3D.new()
	horn.name = "Alarm"
	horn.stream = preload("res://assets/audio/vehicle/alarm.wav")
	horn.position = Vector3(0, 0.7, -1.5)
	horn.unit_size = 7.0
	horn.max_distance = 22.0
	horn.volume_db = -13.0
	horn.max_db = horn.volume_db
	add_child(horn)
	horn.finished.connect(horn.queue_free)
	horn.play()


func _end_exit(player: CharacterBody3D) -> void:
	if is_instance_valid(player):
		remove_collision_exception_with(player)


func _release(feet: Vector3, at_door := false) -> void:
	if _occupant:
		_occupant.queue_free()
		_occupant = null
	driver.global_position = feet
	driver.collision_layer = _layers.x
	driver.collision_mask = _layers.y
	if at_door:
		# Jolt sweeps the capsule from the seat to the door for one tick.
		add_collision_exception_with(driver)
		get_tree().physics_frame.connect(_end_exit.bind(driver), CONNECT_ONE_SHOT)
		driver.move_and_collide(Vector3.DOWN * 0.08)
	driver.remove_meta("active_vehicle")
	driver.show()
	driver.set_controls_enabled(true)
	if is_instance_valid(_return_camera) and _return_camera.is_inside_tree():
		_return_camera.make_current()
	driver = null
	throttle = 0
	steer = 0
	handbrake = false
	boost = false
	brake = true
	_stopping = false
	_backing = false
	_last_speed = 0.0


func _exit_tree() -> void:
	if is_instance_valid(driver) and driver.is_inside_tree():
		_release(global_position + Vector3.UP * 0.2)


func _controls() -> void:
	steer = Input.get_axis("vehicle_steer_right", "vehicle_steer_left")
	var previous_direction := signf(throttle)
	throttle = Input.get_axis("vehicle_brake", "vehicle_accelerate")
	var direction := signf(throttle)
	var speed := -global_basis.z.dot(linear_velocity)
	# A rebound can reverse velocity without the driver asking to stop.
	# An impact can take off much more speed in one tick than tire braking.
	var hit := _stopping and (speed - _last_speed) * direction > 0.45 and get_contact_count() > 0
	_last_speed = speed
	if direction != previous_direction or hit:
		_stopping = speed * direction < -0.6
	brake = _stopping or (is_zero_approx(throttle) and absf(speed) < 0.65)
	handbrake = Input.is_action_pressed("vehicle_handbrake")
	boost = Input.is_action_pressed("vehicle_boost") and throttle > 0
	# Turn the nose toward the input even while coasting out of reverse.
	if speed >= -0.6 or direction < 0:
		_backing = speed <= 0.6 and direction < 0 and not brake
	if _backing:
		steer = -steer
