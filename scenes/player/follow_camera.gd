extends Camera3D

signal tapped

const MODES := {"follow": [4.1, -11.0], "shoulder": [2.35, -6.0], "wide": [6.6, -19.0]}
const DRAG_THRESHOLD := 6.0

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
var _last_angle := Vector3.INF
var _offset := Vector3(0, 1.35, 0)
var _fight_time := 0.0
var _fight_angle := 0.0
var _orbit_bias := 0.0
var _press_time := -1
var _drag := Vector2.ZERO
var _dragging := false
var _clearance := 4.1
var _probe := PhysicsShapeQueryParameters3D.new()
var _buffer := BoxShape3D.new()
var _wall_side := 0.0


func _ready() -> void:
	process_priority = $PhantomCameraHost.process_priority + 1
	_probe.collision_mask = phantom.collision_mask
	_buffer.size = Vector3(2.28, 0.36, 0.36)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_press_time = -1


func _unhandled_input(event: InputEvent) -> void:
	if not current or not get_parent().controls_enabled or $Sidearm.aiming:
		return
	if event.is_action_pressed("camera_toggle_mode"):
		var modes := MODES.keys()
		apply_camera_tuning({"preset": modes[(modes.find(mode) + 1) % modes.size()]})
	elif event.is_action_pressed("pause"):
		_press_time = -1
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		_press_time = -1
	elif event is InputEventMouseButton and event.is_action("melee_attack"):
		if event.pressed:
			_press_time = Time.get_ticks_msec()
			_drag = Vector2.ZERO
			_dragging = false
		else:
			if _press_time >= 0 and not _dragging and Time.get_ticks_msec() - _press_time < 300:
				tapped.emit()
			_press_time = -1
	elif event is InputEventMouseMotion and _press_time >= 0:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_press_time = -1
			return
		if not _dragging:
			_drag += event.screen_relative
			if _drag.length() < DRAG_THRESHOLD:
				return
			_dragging = true
		_cancel_orbit()
		yaw = wrapf(yaw - event.screen_relative.x * 0.003, -PI, PI)
		set_follow_pitch(pitch - event.screen_relative.y * 0.075)


func set_follow_pitch(degrees: float) -> void:
	pitch = clampf(degrees, -55, 12)


func guide_forward(direction: Vector3, delta: float) -> Vector3:
	if $Sidearm.aiming or (_press_time >= 0 and _dragging) or Input.is_action_pressed("camera_look_back"):
		return direction
	for walk: Path3D in get_tree().get_nodes_in_group(&"elevated_walk"):
		var local := walk.to_local(get_parent().global_position)
		var curve := walk.curve
		var offset := curve.get_closest_offset(local)
		var center := curve.sample_baked(offset)
		if absf(local.y - center.y) > 0.5 or local.distance_to(center) > 1.8:
			continue
		var before := curve.sample_baked(maxf(0, offset - 3.0))
		var after := curve.sample_baked(minf(curve.get_baked_length(), offset + 3.0))
		var along := (walk.global_basis * (after - before)).slide(Vector3.UP).normalized()
		if direction.dot(along) < 0:
			along = -along
		if direction.normalized().dot(along) < cos(deg_to_rad(40)):
			continue
		# Start walking along the path immediately; let the camera catch up smoothly.
		yaw = lerp_angle(yaw, atan2(-along.x, -along.z), 1.0 - exp(-6.0 * delta))
		var right := along.cross(Vector3.UP)
		var lateral := (walk.global_basis * (center - local)).dot(right)
		# Leave room to pick a lane, steering inward only near the railings.
		var correction := lateral - clampf(lateral, -0.5, 0.5)
		return (along + right * correction * 0.4).normalized() * direction.length()
	return direction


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


func follow_from_launch(chase: Camera3D, heading: float) -> void:
	# Showing the rider starts Phantom's tween from this pose. Stay parallel to the hull.
	global_transform = chase.global_transform
	phantom.set_third_person_rotation(chase.global_rotation)
	yaw = heading
	fov = chase.fov


func impact(speed: float) -> void:
	trauma = maxf(trauma, clampf(speed / 10, 0, 1))


func frame_opponent(opponent: CharacterBody3D, _health: int) -> void:
	var direction: Vector3 = opponent.global_position - get_parent().global_position
	var bearing := angle_difference(yaw - _orbit_bias, atan2(-direction.x, -direction.z))
	if absf(bearing) < 0.95 and _fight_time <= 0:
		_fight_angle = bearing - (0.95 if bearing > -0.1 else -0.95)
	_fight_time = 1.1 if absf(bearing) < 0.95 else 0.0


func _cancel_orbit() -> void:
	_fight_time = 0.0
	_orbit_bias = 0.0


func clear_effects() -> void:
	_press_time = -1
	blur.hide()
	_cancel_orbit()
	trauma = 0.0
	_last_angle = Vector3.INF


func track(delta: float, speed: float, swimming: bool, crouch: bool) -> void:
	if $Sidearm.aiming:
		clear_effects()
		set_process(true)
		return
	if not current:
		clear_effects()
		return
	var blend := 1.0 - exp(-8 * delta)
	var sprint := smoothstep(4.0, 7.5, speed)
	# Walk in the displayed direction without snapping back to the pre-fight heading.
	_fight_time = maxf(0, _fight_time - delta)
	if speed > 0.01 or swimming:
		_cancel_orbit()
	var previous_bias := _orbit_bias
	_orbit_bias = lerpf(_orbit_bias, _fight_angle if _fight_time > 0 else 0.0, blend)
	yaw = wrapf(yaw + (_orbit_bias - previous_bias), -PI, PI)
	var angle := yaw + (PI if Input.is_action_pressed("camera_look_back") else 0.0)
	var shoulder := 0.48 if mode == "shoulder" else 0.0
	var height := 1.64 if swimming else (0.97 if crouch else 1.35)
	var cargo = get_parent().cargo
	var length := distance
	if is_instance_valid(cargo.ride):
		length = maxf(length, 5.8)
		height = 1.75
	elif cargo.approaching and not _near_interior():
		length = maxf(length, 6.6)
		height = lerpf(height, 2.25, smoothstep(2.35, 6.6, _clearance))
	elif get_parent().is_climbing():
		height = 1.78
	# Keep the spring arm on the same side during a swim handoff. A look-back
	# flip would send the tween through the swimmer instead of around them.
	if $PhantomCameraHost.get_trigger_pcam_tween() and get_parent().is_swimming():
		if absf(angle_difference(phantom.get_third_person_rotation().y, angle)) > PI / 2:
			angle = wrapf(angle + PI, -PI, PI)
			if not Input.is_action_pressed("camera_look_back"):
				yaw = angle
	_offset = _offset.lerp(Vector3(shoulder, height, 0).rotated(Vector3.UP, angle), blend)
	length += sprint * 0.55
	fov = lerpf(fov, minf(150, base_fov + sprint * 7), blend)
	_time += delta
	trauma = move_toward(trauma, 0, delta * 2.3)
	var noise := Vector3(sin(_time * 47), cos(_time * 41), sin(_time * 31))
	var tilt := minf(-5, pitch) if swimming else pitch + 3 * sprint
	var orbit := Vector3(deg_to_rad(tilt), angle, 0) + noise * shake * trauma * trauma * 0.035
	phantom.follow_offset = _offset
	if not swimming and not get_parent().is_climbing() and not is_instance_valid(cargo.ride):
		orbit = _frame_near_walls(delta, orbit, length)
	else:
		_wall_side = 0.0
		_clearance = length
		phantom.spring_length = lerpf(phantom.spring_length, length, blend)
	phantom.set_third_person_rotation(orbit)
	set_process(true)


func _near_interior() -> bool:
	# The automatic door sensor extends onto the terrace. Keep cargo in view
	# there, but start narrowing one walking stride before the threshold.
	for portal in get_tree().get_nodes_in_group(&"enterable_interior"):
		var inside := portal.get_node_or_null("Inside") as Area3D
		if inside and inside.overlaps_body(get_parent()):
			return true
		var door := portal.get_node_or_null("Door") as Area3D
		if door and door.overlaps_body(get_parent()) and portal.to_local(get_parent().global_position).z < 0.9:
			return true
	return false


func _frame_near_walls(delta: float, orbit: Vector3, length: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var heading := Basis(Vector3.UP, orbit.y)
	var direction := Basis.from_euler(orbit).z
	var pivot: Vector3 = get_parent().global_position + Vector3.UP * _offset.y
	# A change in requested distance (e.g. a passing cargo drone) isn't a collision.
	var reach := maxf(length, _clearance)
	_probe.transform = Transform3D(heading, get_parent().global_position + _offset)
	_probe.motion = direction * reach
	_probe.shape = phantom.shape
	var hit := space.cast_motion(_probe)[0]
	var limit := reach if hit == 1.0 else maxf(0.04, reach * hit - phantom.margin - 0.05)
	# Sense the jamb before the lens reaches it, without probing the floor or lintel.
	_probe.transform = Transform3D(heading, pivot)
	_probe.shape = _buffer
	var edge := space.cast_motion(_probe)[0]
	var target := minf(length, limit)
	if edge < 1.0:
		target = minf(target, maxf(0.04, reach * edge - phantom.margin))
	var speed := maxf(3.6, distance * 1.05) if target < _clearance else 3.4
	_clearance = move_toward(_clearance, target, delta * speed)
	var close := 1.0 - smoothstep(0.55, distance, _clearance)
	if close <= 0:
		_wall_side = 0.0
		phantom.spring_length = _clearance
		return orbit
	# Slide along the wall rather than looking straight down. Keep the chosen
	# side until the obstacle clears, even when the player reverses direction.
	if _wall_side == 0.0 or absf(angle_difference(phantom.get_third_person_rotation().y, orbit.y)) > PI / 2:
		_wall_side = -1.0 if get_parent().velocity.dot(heading.x) >= 0 else 1.0
		_probe.shape = phantom.shape
		_probe.motion = heading.x * _wall_side * 0.95
		var available := space.cast_motion(_probe)[0]
		if available < 1.0:
			_probe.motion = -_probe.motion
			if space.cast_motion(_probe)[0] > available:
				_wall_side = -_wall_side
	var side := _wall_side * 0.95 * close
	var ahead := 0.56 * close
	var back := _clearance * cos(orbit.x) + ahead
	var horizontal := Vector2(side, back).length()
	var lift := 1.0 - smoothstep(deg_to_rad(-6), 0.0, orbit.x)
	var rise := lerpf(-horizontal * tan(orbit.x), 0.9, close * lift)
	phantom.follow_offset = _offset.lerp(Vector3.UP * _offset.y, close) - heading.z * ahead
	phantom.spring_length = Vector3(side, rise, back).length()
	orbit.x = -atan2(rise, horizontal)
	orbit.y += atan2(side, back)
	return orbit


func _process(_delta: float) -> void:
	# Aim follows mouse input on every draw, after Phantom writes the follow pose.
	if $Sidearm.aiming:
		global_transform = $Sidearm.sight()
		return
	# Sample once after the last physics tick. Repeated draws keep the same blur.
	set_process(false)
	if not current or not get_parent().controls_enabled:
		clear_effects()
		return
	var angle := global_rotation
	if not _last_angle.is_finite():
		_last_angle = angle
	var motion := Vector2(angle_difference(angle.y, _last_angle.y), angle.x - _last_angle.x)
	_last_angle = angle
	var smear := (motion * motion_blur / deg_to_rad(fov)).limit_length(0.055)
	blur.visible = not smear.is_zero_approx()
	if blur.visible:
		blur.material.set_shader_parameter("smear", smear)
