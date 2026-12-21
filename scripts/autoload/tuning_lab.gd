extends Node

signal tuning_changed(state: Dictionary)

const Http := preload("res://scripts/lab/tuning_lab_http.gd")
const Lookdev := preload("res://scripts/core/lookdev_camera.gd")
const Presets := preload("res://scripts/core/environment_presets.gd")
const DEFAULT_PORT := 18484
const DEFAULTS := {
	"camera": {"preset": "hero_street", "fov": Lookdev.SHOTS[Lookdev.DEFAULT_CAMERA][2], "shake": 0.0, "motion_blur": 0.0},
	"environment": {"preset": "sf_dusk_rain", "exposure": 1.1, "fog_density": 0.021, "bloom": 0.07},
	"vehicle": {"suspension_stiffness": 50.0, "drift_grip": 1.0, "boost_force": 2500.0},
	"character": {"pose": "idle", "speed": 5.0},
}
const LIMITS := {
	"pitch": Vector2(-68, 22), "yaw": Vector2(-180, 180), "distance": Vector2(1.5, 10),
	"fov": Vector2(10, 150), "shake": Vector2(0, 1), "motion_blur": Vector2(0, 1),
	"exposure": Vector2(0.05, 8), "fog_density": Vector2(0, 1), "bloom": Vector2(0, 1),
	"suspension_stiffness": Vector2(0, 1000), "drift_grip": Vector2(0, 3),
	"boost_force": Vector2(0, 100000), "speed": Vector2(0, 100),
}

var last_error := ""
var _state: Dictionary = DEFAULTS.duplicate(true)
var _capture_in_progress := false


func _ready() -> void:
	if not OS.is_debug_build():
		return
	var env_port := OS.get_environment("TUNING_LAB_PORT")
	if "--tuning-lab" not in OS.get_cmdline_user_args() and not OS.has_environment("TUNING_LAB_PORT"):
		return
	var port := DEFAULT_PORT
	if OS.has_environment("TUNING_LAB_PORT"):
		if not env_port.is_valid_int() or env_port.to_int() < 1 or env_port.to_int() > 65535:
			push_error("TUNING_LAB_PORT must be an integer from 1 to 65535.")
			return
		port = env_port.to_int()
	var server := Http.new()
	add_child(server)
	server.request_received.connect(_on_request)
	var error := server.listen(port)
	if error != OK:
		push_error("Tuning Lab failed to listen on 127.0.0.1:%d: %s" % [port, error_string(error)])
		server.queue_free()
		return
	print("Tuning Lab listening on http://127.0.0.1:%d" % port)


func get_state() -> Dictionary:
	var state := _state.duplicate(true)
	var camera := get_viewport().get_camera_3d()
	if camera and camera.has_method("camera_tuning"):
		state.camera = camera.camera_tuning()
	else:
		if state.camera.has("pitch"):
			state.camera = DEFAULTS.camera.duplicate()
		if camera:
			state.camera.fov = camera.fov
	if camera is Lookdev:
		state.camera.preset = String(camera.active_shot)
		state.camera.shake = camera.trauma
		state.camera.motion_blur = camera.motion_blur
		state.environment.preset = String(camera.active_environment)
	var world := _active_world(camera)
	if is_instance_valid(world) and world.environment != null:
		state.environment.exposure = world.environment.tonemap_exposure
		state.environment.fog_density = world.environment.volumetric_fog_density
		state.environment.bloom = world.environment.glow_bloom
	return state


func apply_tuning(params: Dictionary) -> bool:
	last_error = ""
	var state := get_state()
	for group in params:
		if not state.has(group) or not params[group] is Dictionary:
			return _reject("Invalid tuning group: %s" % group)
		for key in params[group]:
			if not state[group].has(key) or not _is_valid(group, key, params[group][key]):
				return _reject("Invalid value for %s.%s" % [group, key])
	if params.is_empty():
		return true

	var camera_changes: Dictionary = params.get("camera", {})
	var environment_changes: Dictionary = params.get("environment", {})
	if camera_changes.has("preset") and Lookdev.SHOTS.has(StringName(camera_changes.preset)):
		state.camera.fov = Lookdev.SHOTS[StringName(camera_changes.preset)][2]
		state.camera.shake = 0.0
	if environment_changes.has("preset"):
		var preset: Dictionary = Presets.PRESETS[StringName(environment_changes.preset)]
		state.environment.exposure = preset.tonemap_exposure
		state.environment.fog_density = preset.volumetric_fog_density
		state.environment.bloom = preset.glow_bloom
	for group in params:
		state[group].merge(params[group], true)
	_state = state
	_apply_scene(camera_changes, environment_changes)
	tuning_changed.emit(get_state())
	return true


func _is_valid(group: String, key: String, value: Variant) -> bool:
	if key == "preset":
		if not value is String and not value is StringName:
			return false
		if group == "camera":
			var camera := get_viewport().get_camera_3d()
			if camera and camera.has_method("camera_tuning"):
				return camera.MODES.has(String(value))
			return Lookdev.SHOTS.has(StringName(value))
		return Presets.PRESETS.has(StringName(value))
	if key == "pose":
		return value is String and not value.strip_edges().is_empty() and value.length() <= 128
	if not value is float and not value is int:
		return false
	var range_limit: Vector2 = LIMITS[key]
	return is_finite(value) and value >= range_limit.x and value <= range_limit.y


func _active_world(camera: Camera3D) -> WorldEnvironment:
	if camera is Lookdev:
		return camera.world
	var scene := get_tree().current_scene
	if scene != null:
		if scene is WorldEnvironment:
			return scene
		var matches := scene.find_children("*", "WorldEnvironment", true, false)
		if not matches.is_empty():
			return matches[0] as WorldEnvironment
	return null


func _apply_scene(camera_changes: Dictionary, environment_changes: Dictionary) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera_changes.is_empty() and is_instance_valid(camera):
		if camera is Lookdev:
			if camera_changes.has("preset"):
				camera.apply_camera_preset(StringName(_state.camera.preset))
			if camera_changes.has("shake"):
				camera.set_shake(_state.camera.shake)
			camera.motion_blur = _state.camera.motion_blur
		if camera.has_method("apply_camera_tuning"):
			camera.apply_camera_tuning(camera_changes)
		else:
			camera.fov = _state.camera.fov
	if environment_changes.is_empty():
		return
	var world := _active_world(camera)
	if world == null or world.environment == null:
		return
	if environment_changes.has("preset"):
		var preset := StringName(_state.environment.preset)
		if camera is Lookdev:
			camera.apply_environment_preset(preset)
		else:
			var sun: DirectionalLight3D = world.get_meta(&"tuning_sun") if world.has_meta(&"tuning_sun") else null
			Presets.apply(world, preset, sun)
	else:
		world.environment = world.environment.duplicate() as Environment
	world.environment.tonemap_exposure = _state.environment.exposure
	world.environment.volumetric_fog_density = _state.environment.fog_density
	world.environment.glow_bloom = _state.environment.bloom


func _reject(message: String) -> bool:
	last_error = message
	return false


func _on_request(peer: StreamPeerTCP, method: String, path: String, body: String) -> void:
	match "%s %s" % [method, path]:
		"GET /health":
			var scene := get_tree().current_scene
			var state := get_state()
			Http.respond(peer, 200, {
				"status": "ok", "scene": scene.scene_file_path if scene != null else "",
				"preset": state.environment.preset, "camera": state.camera.preset,
			})
		"GET /state":
			Http.respond(peer, 200, get_state())
		"POST /tune", "POST /capture":
			var payload: Variant = JSON.parse_string(body)
			if not payload is Dictionary:
				Http.respond(peer, 400, {"error": "Expected a JSON object."})
			elif path == "/capture":
				_capture(peer, payload.get("path"))
			elif apply_tuning(payload):
				Http.respond(peer, 200, get_state())
			else:
				Http.respond(peer, 422, {"error": last_error})
		_:
			Http.respond(peer, 404, {"error": "Unknown tuning endpoint."})


func _capture(peer: StreamPeerTCP, path: Variant) -> void:
	if not path is String or not path.is_absolute_path() or path.get_extension().to_lower() != "png":
		Http.respond(peer, 422, {"error": "Capture needs an absolute PNG path."})
		return
	if DisplayServer.get_name() == "headless":
		Http.respond(peer, 409, {"error": "Capture requires a rendered display."})
		return
	if _capture_in_progress:
		Http.respond(peer, 409, {"error": "A capture is already in progress."})
		return
	_capture_in_progress = true
	# Godot counts the current draw only after frame_post_draw returns.
	var capture_frame := Engine.get_frames_drawn() + 1
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_capture_in_progress = false
	if image == null or image.is_empty() or image.save_png(path) != OK:
		Http.respond(peer, 500, {"error": "Could not save viewport PNG."})
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		Http.respond(peer, 500, {"error": "Could not read saved PNG size."})
		return
	Http.respond(peer, 200, {
		"ok": true, "path": path, "bytes": file.get_length(), "frame": capture_frame,
	})
