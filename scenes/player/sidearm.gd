extends Node3D

const CAPACITY := 12
const RECHARGE := 1.15
const INTERVAL := 0.15
const SOLIDS := 1 | 4 | 8 | 16

@onready var camera := get_parent() as Camera3D
@onready var player := camera.get_parent() as CharacterBody3D
@onready var hud := $Overlay/Sights

var aiming := false
var ammo := CAPACITY
var reload_time := 0.0
var _held := false
var _tap := false
var _cooldown := 0.0
var _recoil := 0.0
var _raise := 0.0
var _stride := 0.0
var _sway := Vector2.ZERO


func is_available() -> bool:
	return (camera.current and player.controls_enabled and player.is_visible_in_tree()
		and not player.is_swimming() and not player.is_climbing()
		and not is_instance_valid(player.cargo.ride)
		and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"))


func _ready() -> void:
	# Aim after Phantom, which raises its own priority to 300, writes the follow pose.
	process_priority = 301


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"aim_sidearm") and is_available():
		aiming = true
		player.rig.hide()
		show()
		$Overlay.show()
		_raise = 1.0
		camera.clear_effects()
	elif not aiming:
		return
	elif event.is_action_released(&"aim_sidearm"):
		holster()
	elif event.is_action_pressed(&"fire_sidearm"):
		if reload_time <= 0:
			_held = true
			_tap = _cooldown <= 0.08
	elif event.is_action_released(&"fire_sidearm"):
		_held = false
	elif event.is_action_pressed(&"reload_sidearm"):
		_reload()
	elif event is InputEventMouseMotion:
		var look: Vector2 = event.screen_relative
		camera.yaw = wrapf(camera.yaw - look.x * 0.0017, -PI, PI)
		camera.pitch = clampf(camera.pitch - look.y * 0.098, -82, 80)
		_sway = (_sway + look * 0.00012).limit_length(0.023)
	else:
		return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		holster()


func holster() -> void:
	if not aiming:
		return
	aiming = false
	_held = false
	_tap = false
	reload_time = 0.0
	_recoil = 0.0
	_sway = Vector2.ZERO
	$Reload.stop()
	hud.reset()
	$Overlay.hide()
	hide()
	player.rig.show()
	camera.set_follow_pitch(camera.pitch)
	camera.fov = camera.base_fov


func sight(recoil := _recoil) -> Transform3D:
	var eye: Vector3 = player.get_global_transform_interpolated().origin + Vector3.UP * (player.capsule.shape.height - 0.17)
	var angles := Vector3(deg_to_rad(camera.pitch + recoil), camera.yaw, 0)
	return Transform3D(Basis.from_euler(angles), eye)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if not aiming:
		return
	if not is_available():
		holster()
		return
	if reload_time > 0:
		reload_time = maxf(0, reload_time - delta)
		if reload_time == 0:
			ammo = CAPACITY
	elif (_tap or _held) and is_zero_approx(_cooldown):
		if ammo > 0:
			_fire()
		else:
			_reload()
		_tap = false
	_recoil *= exp(-10.0 * delta)


func _process(delta: float) -> void:
	if not aiming:
		return
	_animate(delta)
	# Shots use the tick's recoil; the drawn view keeps settling between ticks.
	var since := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	camera.global_transform = sight(_recoil * exp(-10.0 * since))


func _reload() -> void:
	if reload_time > 0 or ammo == CAPACITY:
		return
	_held = false
	_tap = false
	reload_time = RECHARGE
	if AudioServer.get_driver_name() != "Dummy":
		$Reload.play()


func _fire() -> void:
	var aim := sight()
	var ray := PhysicsRayQueryParameters3D.create(aim.origin, aim.origin - aim.basis.z * 125, SOLIDS)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	ammo -= 1
	_cooldown = INTERVAL
	_recoil += 1.15
	if AudioServer.get_driver_name() != "Dummy":
		$Pulse.pitch_scale = randf_range(0.95, 1.05)
		$Pulse.play()
	var combat := get_tree().get_first_node_in_group(&"melee_combat")
	var confirmed := false
	if not hit.is_empty():
		if combat and hit.collider is CharacterBody3D:
			confirmed = combat.hit_by_shot(hit.collider, hit.position, -aim.basis.z)
		if not confirmed:
			_impact(hit.position)
	get_tree().call_group(&"npc", &"notice", &"gunshot", player.global_position, player, null)
	if not confirmed:
		get_tree().call_group(&"wanted", &"report_crime", &"gunshot", player.global_position, false)
	hud.shot(hit.get("position", ray.to), confirmed, not hit.is_empty())


func _impact(at: Vector3) -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = preload("res://assets/audio/arc_strike.ogg")
	sound.unit_size = 5.0
	sound.max_distance = 60.0
	sound.max_db = -6.0
	sound.pitch_scale = randf_range(0.84, 1.18)
	add_child(sound)
	sound.top_level = true
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()


func _animate(delta: float) -> void:
	_raise = move_toward(_raise, 0, delta * 5.5)
	var dip := smoothstep(0, 1, _raise)
	camera.fov = lerpf(52, camera.base_fov, dip)
	_sway *= exp(-11.0 * delta)
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	_stride += speed * delta * 2.9
	var bob := Vector2(sin(_stride), cos(2 * _stride)) * speed * 0.0012
	var tilt := sin(PI * reload_time / RECHARGE)
	var kick := pow(_cooldown / INTERVAL, 3)
	var offset := bob - _sway
	position = Vector3(0.062 + offset.x, -0.072 + offset.y - 0.12 * dip - 0.046 * tilt, -0.38 + kick * 0.032)
	rotation = Vector3(kick * 0.18 + tilt * 0.32 - dip * 0.38, 0.09 + tilt * 0.42, tilt * 0.85 - kick * 0.045)
	# Keep the sight inside the player's collision radius, including at walls.
	position *= 0.36
	$Arc/Slide.position.z = 0.024 * kick
	$Flash.light_energy = 0.35 * pow(kick, 2)
	hud.charge = ammo
	hud.recharge = reload_time / RECHARGE
	hud.tick(delta, kick)
