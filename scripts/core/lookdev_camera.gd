extends Camera3D

const EnvPresets := preload("res://scripts/core/environment_presets.gd")
const MotionBlurShader := preload("res://shaders/lookdev_camera_blur.gdshader")
const DEFAULT_CAMERA := &"hero_street"
const DEFAULT_ENVIRONMENT := &"sf_dusk_rain"
const CAPTURE_FRAMES := 10
const SHOTS := {
	&"hero_street": [Vector3(6.2, 3.45, 11.0), Vector3(-0.45, 3.55, -22), 52.0],
	&"skyline_low": [Vector3(-5.0, 2.1, 5.6), Vector3(1.25, 12.2, -39), 60.0],
	&"wet_reflection": [Vector3(-1.7, 1.15, 6.5), Vector3(1.0, 0.9, -19), 49.0],
	&"overhead_block": [Vector3(0, 18, 11), Vector3(0, 0, -6), 48.0],
	&"transit_shelter": [Vector3(-8.88, -0.45, -19.6), Vector3(-0.6, 0.9, -10), 61.0],
	&"rooftop": [Vector3(13.3, 11.65, -10.3), Vector3(-10, 4, -36), 58.0],
}

@export var shake_decay := 1.8
@export var max_shake_degrees := Vector3(1.4, 1.2, 0.65)
@onready var world: WorldEnvironment = $"../WorldEnvironment"
@onready var sun: DirectionalLight3D = $"../CoastalMoonlight"
@onready var hud_readout: Label = %LookdevReadout
@onready var hud: CanvasLayer = $"../LookdevHUD"
@onready var rain: GPUParticles3D = $"../CoastalRain"

var active_shot: StringName = DEFAULT_CAMERA
var active_environment: StringName = DEFAULT_ENVIRONMENT
var trauma := 0.0
var motion_blur := 0.0
var _rest_rotation := Vector3.ZERO
var _elapsed := 0.0
var _blur_overlay: ColorRect
var _show_metrics := false


func _ready() -> void:
	# This moves every rendered frame, so it needs no smoothing between physics ticks.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.split("=", true, 1)
		if pair.size() == 2 and pair[0] in ["--capture", "--camera", "--preset"]:
			options[pair[0]] = pair[1]
	var shot := StringName(options.get("--camera", DEFAULT_CAMERA))
	var preset := StringName(options.get("--preset", DEFAULT_ENVIRONMENT))
	if not apply_camera_preset(shot):
		_fail("Unknown lookdev camera: %s" % shot)
		return
	if not apply_environment_preset(preset):
		_fail("Unknown or unavailable environment preset: %s" % preset)
		return
	if options.has("--capture"):
		_capture.call_deferred(options["--capture"])


func apply_camera_preset(preset: StringName) -> bool:
	if not SHOTS.has(preset):
		return false
	var shot: Array = SHOTS[preset]
	global_position = shot[0]
	look_at(shot[1])
	_rest_rotation = rotation
	fov = shot[2]
	set_shake(0.0)
	active_shot = preset
	_update_hud()
	return true


func apply_environment_preset(preset: StringName) -> bool:
	if not EnvPresets.apply(world, preset, sun):
		return false
	active_environment = preset
	rain.visible = preset == &"sf_dusk_rain"
	rain.emitting = rain.visible
	_update_hud()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_current():
		return
	if event.is_action_pressed("toggle_hud"):
		hud.visible = not hud.visible
	elif event.is_action_pressed("toggle_tuning_lab"):
		_show_metrics = not (hud.visible and _show_metrics)
		hud.show()
		_update_hud()
	elif event.is_action_pressed("camera_toggle_mode"):
		var shots := SHOTS.keys()
		apply_camera_preset(shots[(shots.find(active_shot) + 1) % shots.size()])
	elif event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
		var presets := EnvPresets.PRESETS.keys()
		var step := 1 if event.is_action_pressed("move_right") else -1
		apply_environment_preset(presets[wrapi(presets.find(active_environment) + step, 0, presets.size())])
	elif event.is_action_pressed("jump"):
		set_shake(1.0)
	elif event.is_action_pressed("pause"):
		_show_metrics = false
		apply_camera_preset(DEFAULT_CAMERA)
		apply_environment_preset(DEFAULT_ENVIRONMENT)
		motion_blur = 0.0
		hud.show()
	else:
		return
	get_viewport().set_input_as_handled()


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func set_shake(amount: float) -> void:
	_elapsed = 0.0
	rotation = _rest_rotation
	trauma = clampf(amount, 0.0, 1.0)


func _process(delta: float) -> void:
	if is_current():
		var zoom := Input.get_axis("move_forward", "move_back")
		if zoom != 0.0:
			fov = clampf(fov + zoom * 32.0 * delta, 10.0, 150.0)
	var previous := rotation
	if trauma <= 0.0:
		rotation = _rest_rotation
	else:
		_elapsed += delta
		trauma = move_toward(trauma, 0.0, shake_decay * delta)
		var offset := Vector3(sin(_elapsed * 43.0), cos(_elapsed * 37.0), sin(_elapsed * 53.0))
		rotation = _rest_rotation + offset * max_shake_degrees * (trauma * trauma * PI / 180.0)
	_update_motion_blur(rotation - previous)
	if _show_metrics and hud.visible:
		_update_hud()


func _update_motion_blur(motion: Vector3) -> void:
	var smear := Vector2(-motion.y, motion.x) * motion_blur / deg_to_rad(fov)
	if smear.length_squared() < 0.00000001 or DisplayServer.get_name() == "headless":
		if is_instance_valid(_blur_overlay):
			_blur_overlay.hide()
		return
	if not is_instance_valid(_blur_overlay):
		var layer := CanvasLayer.new()
		layer.layer = 0
		add_child(layer)
		_blur_overlay = ColorRect.new()
		_blur_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_blur_overlay)
		_blur_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shader := ShaderMaterial.new()
		shader.shader = MotionBlurShader
		_blur_overlay.material = shader
	var material := _blur_overlay.material as ShaderMaterial
	material.set_shader_parameter("smear", smear.limit_length(0.055))
	_blur_overlay.show()


func _update_hud() -> void:
	if _show_metrics:
		hud_readout.text = "FOV %d°  Fog %.3f  Shake %.2f  Blur %.2f" % [
			roundi(fov), world.environment.volumetric_fog_density, trauma, motion_blur,
		]
		return
	var weather := String(active_environment).trim_prefix("sf_").capitalize()
	hud_readout.text = "%s   /   %s" % [weather, String(active_shot).capitalize()]


func _capture(path: String) -> void:
	if path.is_empty() or DisplayServer.get_name() == "headless":
		_fail("Capture requires a PNG path and a rendered display.")
		return
	for frame in CAPTURE_FRAMES:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_fail("No rendered image to capture.")
		return
	var error := image.save_png(path)
	if error != OK:
		_fail("Could not save %s: %s" % [path, error_string(error)])
		return
	print("Captured %s (%dx%d), camera=%s, preset=%s" % [
		path, image.get_width(), image.get_height(), active_shot, active_environment,
	])
	get_tree().quit()


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
