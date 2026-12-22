extends Camera3D

const MODES := {"follow": [4.1, -11.0], "shoulder": [2.35, -6.0], "wide": [6.6, -19.0]}

@onready var phantom: PhantomCamera3D = $"../PhantomCamera3D"
@onready var blur: ColorRect = $Effects/Blur

var mode := "follow"
var yaw := 0.0
var pitch := -11.0
var distance := 4.1
var shake := 0.35
var motion_blur := 0.2
var base_fov := 60.0
var trauma := 0.0
var _time := 0.0
var _last_angle := Vector2.INF
var _smear := Vector2.ZERO
var _speed := 0.0
var _swimming := false
var _crouched := false
var _offset := Vector3(0, 1.35, 0)


func _ready() -> void:
	# Aim the phantom before its host copies it to this camera on the same frame.
	process_priority = $PhantomCameraHost.process_priority - 1


func _unhandled_input(event: InputEvent) -> void:
	if not current or not get_parent().controls_enabled or $Sidearm.aiming:
		return
	if event.is_action_pressed("camera_toggle_mode"):
		var modes := MODES.keys()
		apply_camera_tuning({"preset": modes[(modes.find(mode) + 1) % modes.size()]})
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = wrapf(yaw - event.screen_relative.x * 0.003, -PI, PI)
		pitch = clampf(pitch - event.screen_relative.y * 0.16, -68, 22)


func camera_tuning() -> Dictionary:
	return {"preset": mode, "fov": base_fov, "shake": shake, "motion_blur": motion_blur,
		"pitch": pitch, "yaw": rad_to_deg(yaw), "distance": distance}


func apply_camera_tuning(changes: Dictionary) -> void:
	if changes.has("preset"):
		mode = changes.preset
		distance = MODES[mode][0]
		pitch = MODES[mode][1]
	pitch = changes.get("pitch", pitch)
	distance = changes.get("distance", distance)
	if changes.has("yaw"):
		yaw = deg_to_rad(changes.yaw)
	base_fov = changes.get("fov", base_fov)
	motion_blur = changes.get("motion_blur", motion_blur)
	if changes.has("shake"):
		shake = changes.shake
		trauma = 1.0


func impact(speed: float) -> void:
	trauma = maxf(trauma, clampf(speed / 10, 0, 1))


func clear_effects() -> void:
	blur.hide()
	trauma = 0.0
	_last_angle = Vector2.INF
	_smear = Vector2.ZERO


## Player state from the last physics tick. The view itself moves every rendered frame.
func track(_delta: float, speed: float, swimming: bool, crouch: bool) -> void:
	_speed = speed
	_swimming = swimming
	_crouched = crouch


func _process(delta: float) -> void:
	# The host restores inherited interpolation whenever its phantom changes.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if current and get_parent().controls_enabled and not $Sidearm.aiming:
		_aim(delta)
	else:
		clear_effects()
	# The phantom adds this to the player's tick position, so carry it to the displayed one.
	var player := get_parent() as Node3D
	phantom.follow_offset = _offset + player.get_global_transform_interpolated().origin - player.global_position


func _aim(delta: float) -> void:
	var blend := 1.0 - exp(-8 * delta)
	var sprint := smoothstep(4.0, 7.5, _speed)
	var angle := yaw + (PI if Input.is_action_pressed("camera_look_back") else 0.0)
	var shoulder := 0.48 if mode == "shoulder" else 0.0
	var height := 1.64 if _swimming else (0.97 if _crouched else 1.35)
	var cargo = get_parent().cargo
	var length := distance
	if is_instance_valid(cargo.ride):
		length = maxf(length, 5.8)
		height = 1.75
	elif cargo.approaching:
		length = maxf(length, 6.6)
		height = 2.25
	elif get_parent().is_climbing():
		height = 1.78
	_offset = _offset.lerp(Vector3(shoulder, height, 0).rotated(Vector3.UP, angle), blend)
	phantom.spring_length = lerpf(phantom.spring_length, length + sprint * 0.55, blend)
	fov = lerpf(fov, minf(150, base_fov + sprint * 7), blend)
	_time += delta
	trauma = move_toward(trauma, 0, delta * 2.3)
	var noise := Vector3(sin(_time * 47), cos(_time * 41), sin(_time * 31))
	var tilt := minf(-5, pitch) if _swimming else pitch + 3 * sprint
	var orbit := Vector3(deg_to_rad(tilt), angle, 0) + noise * shake * trauma * trauma * 0.035
	phantom.set_third_person_rotation(orbit)
	_blur(delta, Vector2(orbit.y, orbit.x))


func _blur(delta: float, angle: Vector2) -> void:
	if not _last_angle.is_finite():
		_last_angle = angle
	var motion := Vector2(angle_difference(angle.x, _last_angle.x), angle.y - _last_angle.y)
	_last_angle = angle
	# Expose for 1/60 s at any frame rate, and ride over frames between mouse reports.
	var target := (motion / maxf(delta * 60.0, 0.001) * motion_blur / deg_to_rad(fov)).limit_length(0.055)
	_smear = _smear.lerp(target, 1.0 - exp(-60.0 * delta))
	blur.visible = _smear.length_squared() > 0.0000001
	if blur.visible:
		blur.material.set_shader_parameter("smear", _smear)
