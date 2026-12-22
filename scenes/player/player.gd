extends CharacterBody3D

signal swimming_changed(active: bool)

@onready var camera := $Camera
@onready var rig := $Rig
@onready var capsule := $CollisionShape3D
@onready var sidearm := $Camera/Sidearm

var controls_enabled := true
var _swimming := false
var _crouched := false
var _jump_window := 0.0
var _punch_step := 0.0
var _coyote := 0.0
var _grip := preload("res://scenes/player/wall_grip.gd").new()
var _melee := preload("res://scripts/animation/melee_pose.gd").new()
var cargo := preload("res://scenes/player/cargo_hitch.gd").new()
var _footfalls := preload("res://scripts/audio/footfalls.gd").new()
var _contacts := preload("res://scripts/animation/shoe_contacts.gd").new()


func _ready() -> void:
	rig.add_child(_contacts)
	camera.yaw = global_rotation.y
	_set_height(1.82)


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	velocity = Vector3.ZERO
	_jump_window = 0.0
	_grip.release()
	cargo.release()
	_lower_guard()
	if enabled:
		camera.make_current()
	else:
		sidearm.holster()
		camera.clear_effects()
		_contacts.hide()


func is_swimming() -> bool:
	return _swimming


func is_climbing() -> bool:
	return not _grip.normal.is_zero_approx()


func can_melee() -> bool:
	return not is_climbing() and not is_instance_valid(cargo.ride)


func begin_melee_step(duration: float) -> void:
	_punch_step = duration


func punch() -> void:
	rig.punch_time = 0.35
	_melee.punch()


func _lower_guard() -> void:
	_punch_step = 0.0
	rig.punch_time = 0
	_melee.reset()


func melee_impact(received: bool) -> void:
	camera.impact(6.5 if received else 4.0)
	if received:
		_melee.flinch()


func set_outfit(id: String) -> bool:
	if not rig.set_outfit(id):
		return false
	_lower_guard()
	return true


func _water_surface() -> float:
	var query := PhysicsPointQueryParameters3D.new()
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = 64
	query.position = global_position
	for hit in get_world_3d().direct_space_state.intersect_point(query):
		if hit.collider.is_in_group("swimmable"):
			return hit.collider.global_position.y
	return -INF


func _set_height(height: float) -> void:
	capsule.shape.height = height
	capsule.position.y = height * 0.5


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		return
	var surface := _water_surface()
	var depth := surface - global_position.y
	var submerged := depth > (0.82 if _swimming else 1.05) and (_swimming or velocity.y <= 0)
	if _swimming != submerged:
		_swimming = submerged
		swimming_changed.emit(_swimming)
		if _swimming:
			camera.impact(absf(velocity.y))
			_footfalls.plunge(self, surface)
			velocity.y = maxf(velocity.y, -2.0)

	var crouch := not _swimming and Input.is_action_pressed("crouch")
	if crouch != _crouched and (crouch or not test_move(global_transform, Vector3.UP * 0.57)):
		_crouched = crouch
		_set_height(1.25 if crouch else 1.82)

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if cargo.step(self, delta, not (_swimming or _crouched or is_climbing())):
		_contacts.hide()
		_lower_guard()
		_jump_window = 0.0
		_coyote = 0.0
		return
	var direction := Vector3(input.x, 0, input.y).rotated(Vector3.UP, camera.yaw)
	if input.y < 0 and is_zero_approx(input.x) and is_on_floor() and not (_swimming or is_climbing()):
		direction = camera.guide_forward(direction, delta)
	if not _swimming and not _crouched and rig.grip_suit and get_meta(&"can_climb", false) \
			and Input.is_action_pressed("jump") and _grip.step(self, input, direction):
		_lower_guard()
		_jump_window = 0.0
		_coyote = 0.0
		move_and_slide()
		if is_on_floor() and input.y > 0:
			_grip.release()
		rig.climb(get_position_delta().slide(global_basis.z), _grip.mantle)
		_contacts.hide()
		camera.track(delta, 0, false, false)
		return
	if is_climbing():
		_grip.release()
		velocity = Vector3.ZERO
	var fast := Input.is_action_pressed("sprint")
	# The assisted step supplies movement and facing until the fist lands.
	if _punch_step > 0.0 and not (_swimming or sidearm.aiming):
		_punch_step -= delta
		direction = Vector3.ZERO
		velocity.x = 0.0
		velocity.z = 0.0
	elif input.length_squared() > 0.01:
		var heading := lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-16 * delta))
		# Limit the heel's sideways sweep without delaying the movement input.
		if is_on_floor() and not (fast or _crouched or _swimming):
			heading = rotate_toward(rotation.y, heading, 4.2 * delta)
		rotation.y = heading
	var speed := 1.05 if _crouched else 1.65
	if _swimming:
		speed = (3.7 if fast else 2.2) * float(get_meta(&"swim_multiplier", 1.0))
	elif sidearm.aiming:
		rotation.y = camera.yaw
	elif fast and not _crouched:
		speed = 7.5 * float(get_meta(&"sprint_multiplier", 1.0))
	var acceleration := 8.0 if _swimming else (29.0 if is_on_floor() else 11.0)
	var planar := Vector3(velocity.x, 0, velocity.z).move_toward(direction * speed, acceleration * delta)
	velocity.x = planar.x
	velocity.z = planar.z

	_coyote = 0.1 if is_on_floor() else _coyote - delta
	_jump_window = 0.12 if Input.is_action_just_pressed("jump") else _jump_window - delta
	if _swimming:
		velocity.y = clampf((depth - 1.34) * 6.0, -2.0, 4.0)
		if _jump_window > 0 and is_on_wall() and depth < 1.55:
			# A push off the quay only clears low docks. Jolt checks the full path.
			velocity.y = 10.0
			_jump_window = 0.0
			_swimming = false
			swimming_changed.emit(false)
	elif _jump_window > 0 and _coyote > 0 and not _crouched:
		_footfalls.jump(self, depth)
		velocity.y = 6.8
		_jump_window = 0.0
		_coyote = 0.0
	else:
		velocity.y -= 18.0 * delta
	var fall := -velocity.y
	move_and_slide()
	if is_on_floor() and fall > 4.0:
		camera.impact(fall)
	var travel := get_position_delta()
	var pace := Vector2(travel.x, travel.z).length() / delta
	var previous: float = rig.cycle
	rig.animate(delta, pace, _swimming, _crouched, is_on_floor())
	camera.track(delta, planar.length(), _swimming, _crouched)
	if _swimming or not rig.visible:
		_lower_guard()
		_contacts.hide()
	else:
		_melee.apply(rig.skeleton, delta, rig.punch_time)
		_contacts.follow(self, rig.skeleton)
	var strike := 0.25 if _swimming or _crouched else lerpf(0.25, 0.44, smoothstep(2, 5.5, pace))
	_footfalls.advance(self, _contacts, delta, pace, previous, rig.cycle, strike,
		_crouched, depth, _swimming, fall)
