extends SceneTree

const Pose := preload("res://scripts/animation/outfit_pose.gd")
const WALK := "res://assets/models/characters/outfit_walk.glb"
const WARDROBE := "res://assets/models/characters/outfits.json"
const FPS := 24
const FRAME_COUNT := 72
const SWITCH_FRAMES := [16, 35]
const ANGLE_TOLERANCE := 0.002
const POSITION_TOLERANCE := 0.0001
const WORLD_HIPS_TOLERANCE := 0.001

var _failures := 0
var _worst_turn := 0.0
var _worst_offset := 0.0
var _stage := Node3D.new()
var _status: Label


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_stage)
	var wardrobe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WARDROBE))
	var outfits := {}
	for item in wardrobe.outfits:
		outfits[item.id] = load(WARDROBE.get_base_dir().path_join(item.file)) as PackedScene
	var casual: PackedScene = outfits.get(wardrobe.default_outfit)
	var climbing: PackedScene = outfits.get("climbing-suit")
	var motion_scene := load(WALK) as PackedScene
	if not _check(casual != null and climbing != null and motion_scene != null, "outfit and walk scenes load"):
		quit(1)
		return
	var motion := motion_scene.instantiate() as Node3D
	motion.hide()
	_stage.add_child(motion)
	var player := motion.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if not _check(player != null and player.has_animation(&"Walking"), "the shared Walking clip imports"):
		quit(1)
		return
	var source := _rig(motion)
	var casual_reference := _actor(casual, -2.0)
	var climbing_reference := _actor(climbing, 0.0)
	var live := _actor(casual, 2.0)
	var casual_rig := _rig(casual_reference)
	var climbing_rig := _rig(climbing_reference)
	var live_rig := _rig(live)
	if not _check(source != null and casual_rig != null and climbing_rig != null and live_rig != null,
			"all scenes contain imported skeletons"):
		quit(1)
		return
	if not _check(source.get_bone_count() == 28 and _shares_hierarchy(source, casual_rig)
			and _shares_hierarchy(source, climbing_rig), "both outfits share the walk's 28-bone hierarchy"):
		quit(1)
		return
	var rest := Pose.capture(casual_rig)
	if not _check(not rest.is_empty(), "the shared root/pelvis bone is present"):
		quit(1)
		return
	var length := player.get_animation(&"Walking").length
	player.play(&"Walking")
	player.pause()
	player.seek(0.35, true)
	var sample := Pose.capture(source)
	for bone in source.get_bone_count():
		var target_bone := casual_rig.find_bone(source.get_bone_name(bone))
		if not _check(target_bone != -1, "all source bones exist on casual rig"):
			quit(1)
			return
		casual_rig.set_bone_pose_rotation(target_bone, source.get_bone_pose_rotation(bone))
	var raw_error := _pose_error(sample, Pose.capture(casual_rig)).x
	print("Raw local-rotation copy: %.2f° maximum mismatch against the shared clip." % rad_to_deg(raw_error))

	var capture_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	var preview := "--preview" in OS.get_cmdline_user_args()
	if preview or not capture_dir.is_empty():
		if not _check(DisplayServer.get_name() != "headless", "capture uses a rendered viewport"):
			quit(1)
			return
		_build_preview()

	var live_is_casual := true
	var live_world_offset := live.global_position - casual_reference.global_position
	var max_motion := 0.0
	for frame in FRAME_COUNT:
		var time := fposmod(float(frame) / FPS, length)
		player.seek(time, true)
		var expected := Pose.capture(source)
		_check(Pose.apply(casual_rig, expected), "retarget casual reference")
		_check(Pose.apply(climbing_rig, expected), "retarget climbing reference")
		_check(Pose.apply(live_rig, expected), "retarget live outfit")
		_compare(expected, Pose.capture(casual_rig), "casual reference")
		_compare(expected, Pose.capture(climbing_rig), "climbing reference")
		max_motion = maxf(max_motion, _pose_error(rest, expected).x)

		if frame in SWITCH_FRAMES:
			var before := Pose.capture(live_rig)
			var world_hips_before := _world_hips(live_rig)
			var time_before := player.current_animation_position
			live_is_casual = not live_is_casual
			var replacement := _actor(casual if live_is_casual else climbing, 2.0)
			replacement.hide()
			var replacement_rig := _rig(replacement)
			_check(Pose.transfer(live_rig, replacement_rig, replacement), "carry the pose to the incoming rig")
			var error := _compare(before, Pose.capture(replacement_rig), "switch continuity")
			var world_jump := world_hips_before.distance_to(_world_hips(replacement_rig))
			_check(world_jump <= WORLD_HIPS_TOLERANCE, "switch moved world-space hips %.6f m" % world_jump)
			live_world_offset = world_hips_before - _world_hips(casual_rig if live_is_casual else climbing_rig)
			_check(is_equal_approx(player.current_animation_position, time_before), "switch preserves animation time")
			_check(_pose_error(rest, before).x > 0.1, "switch occurs in motion, not at bind pose")
			_check(_pose_error(rest, Pose.capture(replacement_rig)).x > 0.1, "incoming outfit is already posed")
			live.free()
			live = replacement
			live_rig = replacement_rig
			live.show()
			print("Switch at frame %d, clip %.3fs: %.6f rad turn, %.7f m relative / %.7f m world hips delta." % [
				frame, time_before, error.x, error.y, world_jump])

		_compare(expected, Pose.capture(live_rig), "live outfit follows shared clip")
		var reference_rig := casual_rig if live_is_casual else climbing_rig
		var expected_world_hips := _world_hips(reference_rig) + live_world_offset
		_check(expected_world_hips.distance_to(_world_hips(live_rig)) <= WORLD_HIPS_TOLERANCE,
			"outfit retains its world-space hip alignment at frame %d" % frame)
		if preview or not capture_dir.is_empty():
			_status.text = "LIVE  •  %s  |  CLIP %.2fs" % ["CASUAL" if live_is_casual else "CLIMBING SUIT", time]
			await RenderingServer.frame_post_draw
			if preview and frame == 0:
				await create_timer(1.25).timeout
		if not capture_dir.is_empty():
			var image := root.get_texture().get_image()
			_check(image.save_png(capture_dir.path_join("frame_%03d.png" % frame)) == OK, "capture frame")

	_check(max_motion > 0.5, "the shared clip actually animates the rigs")
	print("Outfit walk: %d frames, %d switches; worst %.6f rad / %.7f m; %d failures." % [
		FRAME_COUNT, SWITCH_FRAMES.size(), _worst_turn, _worst_offset, _failures])
	if preview:
		await create_timer(1.5).timeout
	quit(int(_failures != 0))


func _actor(scene: PackedScene, x: float) -> Node3D:
	var actor := Node3D.new()
	actor.add_child(scene.instantiate())
	actor.position.x = x
	actor.rotation_degrees.y = 203.0
	_stage.add_child(actor)
	return actor


func _rig(actor: Node3D) -> Skeleton3D:
	var skeletons := actor.find_children("*", "Skeleton3D", true, false)
	return null if skeletons.is_empty() else skeletons.front() as Skeleton3D


func _shares_hierarchy(source: Skeleton3D, outfit: Skeleton3D) -> bool:
	if source.get_bone_count() != outfit.get_bone_count():
		return false
	for bone in source.get_bone_count():
		var target := outfit.find_bone(source.get_bone_name(bone))
		if target == -1:
			return false
		var parent := source.get_bone_parent(bone)
		var target_parent := -1 if parent == -1 else outfit.find_bone(source.get_bone_name(parent))
		if outfit.get_bone_parent(target) != target_parent:
			return false
	return true


func _world_hips(skeleton: Skeleton3D) -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(Pose.HIPS)).origin)


func _pose_error(expected: Dictionary, actual: Dictionary) -> Vector2:
	var max_turn := 0.0
	for bone in expected.turns:
		var from: Quaternion = expected.turns[bone]
		var to: Quaternion = actual.turns[bone]
		max_turn = maxf(max_turn, from.angle_to(to))
	var from_hip: Vector3 = expected.hips_offset
	return Vector2(max_turn, from_hip.distance_to(actual.hips_offset))


func _compare(expected: Dictionary, actual: Dictionary, label: String) -> Vector2:
	var error := _pose_error(expected, actual)
	_worst_turn = maxf(_worst_turn, error.x)
	_worst_offset = maxf(_worst_offset, error.y)
	_check(error.x <= ANGLE_TOLERANCE and error.y <= POSITION_TOLERANCE, "%s: %s" % [label, error])
	return error


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_failures += 1
		push_error(label)
	return condition


func _build_preview() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#21394a")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#bdd7e7")
	world.environment.ambient_light_energy = 0.75
	_stage.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-54, -25, 0)
	light.light_color = Color("#fff1dc")
	light.light_energy = 1.15
	light.shadow_enabled = true
	_stage.add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(30, 30)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#2b4351")
	floor_mesh.material = material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	_stage.add_child(ground)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.5, 6)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.85
	_stage.add_child(camera)
	camera.look_at(Vector3(0, 0.99, 0))
	camera.make_current()
	_label("SAME WALK  /  MID-STRIDE OUTFIT SWITCH", 0.02, 0.1, 0.90, 46, Color("#f2f5f3"))
	_label("REFERENCE  •  CASUAL", 0.81, 0.075, 0.34, 24, Color("#d0e9e9"))
	_label("REFERENCE  •  CLIMBING SUIT", 0.81, 0.375, 0.625, 24, Color("#d0e9e9"))
	_status = _label("", 0.81, 0.65, 0.935, 24, Color("#ffdd9e"))


func _label(title: String, y: float, left: float, right: float, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.anchor_left = left
	label.anchor_right = right
	label.anchor_top = y
	label.anchor_bottom = y
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_stage.add_child(label)
	return label
