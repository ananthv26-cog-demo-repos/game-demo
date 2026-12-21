extends SceneTree

const Route := preload("res://scripts/lab/replay_route.gd")
const Lookdev := preload("res://scripts/core/lookdev_camera.gd")
const WARMUP := 6
const EFFECTS := ["ssil", "sdfgi", "ssao", "ssr"]

var camera: Camera3D
var environment: Environment
var output: String
var baseline: String
var limit: float
var reference := {}
var samples: Array[Dictionary] = []
var checks: Array[Dictionary] = []
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.is_debug_build() or args.size() < 4 or DisplayServer.get_name() == "headless":
		_fail("Use the Lab replay command with a rendered debug build.")
		return
	output = args[1]
	limit = args[2].to_float()
	baseline = "" if args[3] == "-" else args[3]
	var plan: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var route := Route.new()
	if not plan is Dictionary or not route.compile(plan):
		_fail("Invalid route: " + route.error)
		return
	if not _load_scene(plan):
		return
	var disabled := args.slice(4)
	var settings := {
		"route": plan, "fps": 60, "warmup": WARMUP, "renderer": RenderingServer.get_current_rendering_method(),
		"engine": Engine.get_version_info().string, "resolution": [root.size.x, root.size.y],
		"near": camera.near, "far": camera.far, "keep_aspect": camera.keep_aspect,
	}
	if not baseline.is_empty():
		var previous: Variant = JSON.parse_string(FileAccess.get_file_as_string(baseline.path_join("manifest.json")))
		if not previous is Dictionary or not previous.get("samples") is Array or not matches(previous.get("settings"), settings):
			_fail("Incompatible baseline: match route, engine, camera and resolution.")
			return
		reference = previous
	if not await _play(route, plan, disabled):
		return
	var effects := {}
	for effect in EFFECTS:
		effects[effect] = environment.get(effect + "_enabled")
	if not reference.is_empty() and samples.size() != reference.samples.size():
		_fail("Baseline has a different number of samples.")
		return
	var manifest := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if manifest == null:
		_fail("Could not write replay manifest.")
		return
	manifest.store_string(JSON.stringify({
		"settings": settings, "effects": effects, "samples": samples, "checks": checks,
		"max_rmse": limit, "ok": not failed,
	}, "\t", true, true))
	manifest.close()
	print("Replay: %d samples, %d comparisons. %s" % [samples.size(), checks.size(), output])
	quit(int(failed))


func _play(route: Route, plan: Dictionary, disabled: PackedStringArray) -> bool:
	var prior_pass := ""
	var before: Image
	for tick in route.frames.size():
		var frame := route.frames[tick]
		if frame.get("side") == -1:
			# Stop shader time and simulation, but keep view-dependent reflections updating.
			if Engine.time_scale != 0.0:
				stop_physics(root)
			Engine.time_scale = 0.0
		var cut: bool = frame.pass != prior_pass or frame.get("side") == -1
		prior_pass = frame.pass
		for draw in range(1 + (WARMUP if cut else 0)):
			await process_frame
			camera.global_transform = frame.pose
			if cut and draw == 0:
				# Mirrors may have cloned the new environment in a deferred callback.
				configure_view(root, disabled, frame.has("side"))
				for viewport in root.find_children("*", "SubViewport", true, false):
					configure_view(viewport, disabled, frame.has("side"))
			await RenderingServer.frame_post_draw
		if not _locked(frame.pose, plan):
			return _fail("Camera or exposure changed at tick %d." % tick)
		if not frame.capture:
			continue
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.get_size() != root.size:
			return _fail("Missing or unexpected viewport image.")
		if not _save_sample(image, frame, tick):
			return false
		if frame.get("side") == -1:
			before = image
		elif frame.get("side") == 1:
			_compare("threshold", before, image)
	return true


static func configure_view(viewport: Viewport, disabled: PackedStringArray, probe: bool) -> void:
	var view := viewport.get_camera_3d()
	if view == null:
		return
	var env := view.environment if view.environment != null else view.get_world_3d().environment
	if env == null:
		return
	for effect in EFFECTS:
		if effect in disabled:
			env.set(effect + "_enabled", false)
	if probe:
		if viewport.use_taa and RenderingServer.get_current_rendering_method() == "forward_plus":
			viewport.use_taa = false
		env.volumetric_fog_temporal_reprojection_enabled = false


static func stop_physics(node: Node) -> void:
	# A zero time scale still calls _physics_process(0), invalidating velocity calculations.
	node.set_physics_process(false)
	for child in node.get_children(true):
		stop_physics(child)


func _load_scene(plan: Dictionary) -> bool:
	seed(int(plan.seed))
	var scene := load(plan.scene) as PackedScene
	if scene == null or not scene.can_instantiate():
		return _fail("Cannot load " + plan.scene)
	var instance := scene.instantiate()
	root.add_child(instance)
	current_scene = instance
	camera = root.get_camera_3d()
	if camera == null:
		camera = Camera3D.new()
		root.add_child(camera)
		camera.make_current()
	# Retain the real camera: mirror viewports may be bound to it.
	camera.top_level = true
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	camera.attributes = CameraAttributesPractical.new()
	if camera is Lookdev:
		camera.hud.hide()
	if _environment() == null:
		var world := WorldEnvironment.new()
		world.environment = load("res://scenes/world/sf_cyberpunk_environment.tres")
		instance.add_child(world)
	var lab := root.get_node("TuningLab")
	var lighting := {"exposure": plan.exposure}
	if plan.has("preset"):
		if camera.environment != null or camera.get_world_3d().environment == null:
			return _fail("A Lab preset requires a WorldEnvironment without a camera override.")
		lighting.preset = plan.preset
	if not lab.apply_tuning({
		"camera": {"fov": plan.fov, "shake": 0.0, "motion_blur": 0.0},
		"environment": lighting,
	}):
		return _fail(lab.last_error)
	environment = _environment()
	if environment == null:
		return _fail("Could not initialize the scene environment.")
	environment.tonemap_exposure = plan.exposure
	return true


func _environment() -> Environment:
	return camera.environment if camera.environment != null else camera.get_world_3d().environment


func _locked(pose: Transform3D, plan: Dictionary) -> bool:
	return (
		is_instance_valid(camera) and camera.is_current() and camera.global_transform.origin == pose.origin
		and camera.global_basis.is_equal_approx(pose.basis)
		and is_equal_approx(camera.fov, plan.fov) and _environment() == environment
		and is_equal_approx(environment.tonemap_exposure, plan.exposure)
		and camera.attributes != null and not camera.attributes.auto_exposure_enabled
		and is_equal_approx(camera.attributes.exposure_multiplier, 1.0)
	)


func _save_sample(image: Image, frame: Dictionary, tick: int) -> bool:
	var index := samples.size()
	var filename := "%05d.png" % index
	var sample := {
		"file": filename, "name": frame.name, "pass": frame.pass, "tick": tick,
		"frame": Engine.get_frames_drawn() + 1, "position": _xyz(camera.global_position),
		"forward": _xyz(-camera.global_basis.z), "fov": camera.fov, "exposure": environment.tonemap_exposure,
	}
	if image.save_png(output.path_join(filename)) != OK:
		return _fail("Could not save " + filename)
	samples.append(sample)
	if not reference.is_empty():
		if index >= reference.samples.size() or not matches(reference.samples[index], sample):
			return _fail("Mismatched camera or timing at " + filename)
		var original := Image.load_from_file(baseline.path_join(filename))
		if original == null or original.get_size() != image.get_size():
			return _fail("Missing or mismatched baseline image " + filename)
		_compare("baseline", original, image)
	return true


func _compare(kind: String, original: Image, current: Image) -> void:
	var rmse := rgb_rmse(original, current)
	var sample := samples.back() as Dictionary
	var ok := rmse <= limit
	checks.append({"kind": kind, "file": sample.file, "rmse": rmse, "ok": ok})
	print("%s %s %s %s RGB RMSE %.4f %s" % [
		kind, sample.name, sample.pass, sample.file, rmse, "PASS" if ok else "FAIL",
	])
	failed = failed or not ok


static func rgb_rmse(original: Image, current: Image) -> float:
	original.convert(Image.FORMAT_RGB8)
	current.convert(Image.FORMAT_RGB8)
	# Godot averages over RGBA, including the identical opaque alpha channel.
	var metrics := original.compute_image_metrics(current, false)
	return sqrt(metrics.mean_squared * 4.0 / 3.0)


static func matches(saved: Variant, live: Variant) -> bool:
	# Normalize engine ints and floats to the same JSON numbers as the loaded file.
	return saved == JSON.parse_string(JSON.stringify(live, "", true, true))


static func _xyz(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
