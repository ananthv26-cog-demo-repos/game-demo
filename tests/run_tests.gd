extends SceneTree

const Presets := preload("res://scripts/core/environment_presets.gd")
const CameraScript := preload("res://scripts/core/lookdev_camera.gd")
const ENVIRONMENT := "res://scenes/world/sf_cyberpunk_environment.tres"
const THEME := "res://themes/sf_cyberpunk_theme.tres"
const SCENE := "res://scenes/test/lookdev_sf_dusk.tscn"
const EXPECTED_LAYERS := ["world", "player", "vehicle", "npc_traffic", "police_drone", "interactable", "mission_trigger"]
const EXPECTED_ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"crouch": [KEY_CTRL, KEY_C],
	"interact": [KEY_E],
	"enter_exit_vehicle": [KEY_F],
	"vehicle_accelerate": [KEY_W, KEY_UP],
	"vehicle_brake": [KEY_S, KEY_DOWN],
	"vehicle_steer_left": [KEY_A, KEY_LEFT],
	"vehicle_steer_right": [KEY_D, KEY_RIGHT],
	"vehicle_handbrake": [KEY_SPACE],
	"vehicle_boost": [KEY_SHIFT],
	"camera_toggle_mode": [KEY_V],
	"camera_look_back": [KEY_B],
	"toggle_hud": [KEY_H],
	"toggle_minimap": [KEY_M],
	"toggle_tuning_lab": [KEY_F9],
	"pause": [KEY_ESCAPE],
}
const TEXTURE_FILES := {
	"asphalt": ["diff.jpg", "nor_gl.png", "rough.jpg", "arm.jpg"],
	"concrete": ["diff.jpg", "nor_gl.png", "rough.jpg", "arm.jpg"],
	"metal": ["diff.jpg", "nor_gl.png", "rough.jpg", "metal.jpg"],
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_project()
	await preload("res://tests/vehicle_audio_test.gd").run(self, _check)
	_test_environment()
	_test_theme()
	_test_replay()
	var scene := _test_scene()
	_test_tuning(scene)
	if is_instance_valid(scene):
		_test_photo_controls(scene)
		await _test_sound(scene)
	_test_assets()
	if is_instance_valid(scene):
		current_scene = null
		scene.free()
	var patrol := preload("res://tests/patrol_test.gd").new()
	root.add_child(patrol)
	_check(await patrol.run(_check) == true, "street patrol suite completed")
	patrol.free()
	# Allow the audio thread to release stopped playbacks before engine shutdown.
	await create_timer(0.12).timeout
	print("Foundation suite: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures != 0))


func _test_project() -> void:
	print("Test: project settings, 7 physics layers and 21 input actions")
	_check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "forward_plus", "Forward+ configured")
	_check(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "Jolt Physics configured")
	for index in EXPECTED_LAYERS.size():
		var layer := "layer_names/3d_physics/layer_%d" % (index + 1)
		_check(ProjectSettings.get_setting(layer) == EXPECTED_LAYERS[index], "physics " + layer)
	for action in EXPECTED_ACTIONS:
		var keys: Array[int] = []
		if InputMap.has_action(action):
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					keys.append(event.physical_keycode)
		_check(keys == EXPECTED_ACTIONS[action], "physical bindings for " + action)


func _test_environment() -> void:
	print("Test: shared environment and four lighting presets")
	var source := load(ENVIRONMENT) as Environment
	if not _check(source != null, "environment resource loads"):
		return
	_check(source.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES")
	_check(source.ssr_enabled and source.ssao_enabled, "SSR and SSAO")
	_check(source.glow_enabled and source.volumetric_fog_enabled, "bloom and volumetric fog")
	_check(source.sky != null and source.sky.sky_material is PanoramaSkyMaterial, "HDRI panorama")
	var world := WorldEnvironment.new()
	var light := DirectionalLight3D.new()
	_check(not Presets.apply(world, &"sf_dusk_rain"), "rejects missing resource")
	world.environment = source
	_check(not Presets.apply(world, &"unknown"), "rejects unknown preset")
	_check(world.environment == source, "invalid preset does not mutate")
	for name in [&"sf_dusk_rain", &"sf_midnight_neon", &"sf_coastal_fog", &"sf_golden_optimism"]:
		if _check(Presets.apply(world, name, light), "apply " + name):
			_check(world.environment != source, "preset has independent environment")
			_check(is_equal_approx(world.environment.tonemap_exposure, Presets.PRESETS[name].tonemap_exposure), "preset exposure")
	_check(world.environment.sky != null and world.environment.sky.sky_material is ProceduralSkyMaterial, "golden hour sky")
	_check(light.light_color.r > light.light_color.b, "golden hour sunlight")
	_check(world.environment.sdfgi_enabled and not world.environment.ssil_enabled,
		"golden hour bounces sunlight from off-screen surfaces")
	_check(light.light_indirect_energy > 0.0 and light.light_angular_distance > 0.0,
		"sun contributes indirect light and soft shadows")
	_check(Presets.apply(world, &"sf_dusk_rain", light), "switch back to dusk")
	_check(world.environment.sky == source.sky and light.light_color.r < light.light_color.b, "restores original sky and moonlight")
	_check(world.environment.ssil_enabled and not world.environment.sdfgi_enabled,
		"dusk restores screen-space bounce")
	_check(is_zero_approx(light.light_angular_distance), "dusk restores moon shadow settings")
	_check(Presets.apply(world, &"sf_midnight_neon", light), "switch to night")
	var night := world.environment.sky.sky_material as ShaderMaterial
	if _check(night != null, "night uses its own sky"):
		_check(night.get_shader_parameter("panorama") == source.sky.sky_material.panorama, "same cloud field")
		_check(is_equal_approx(night.get_shader_parameter("night"), 1.0), "night preset does not require a clock")
		_check(world.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY, "night sky drives reflections")
	Presets.apply(world, &"sf_golden_optimism", light)
	Presets.apply(world, &"sf_midnight_neon", light)
	Presets.apply(world, &"sf_dusk_rain", light)
	_check(world.environment.sky == source.sky and source.sky.sky_material is PanoramaSkyMaterial,
		"night and golden hour do not mutate rainy dusk")
	light.free()
	world.free()


func _test_theme() -> void:
	print("Test: shared holographic user interface theme")
	var theme := load(THEME) as Theme
	if not _check(theme != null, "theme resource loads"):
		return
	_check(theme.has_stylebox("panel", "PanelContainer"), "panel style")
	_check(theme.has_stylebox("normal", "Button"), "button style")
	_check(theme.has_color("font_color", "Label"), "label style")
	_check(theme.default_font is FontFile, "bundled HUD typeface")
	_check(theme.has_font("font", "LocationTitle"), "location display typeface")
	_check(theme.has_stylebox("background", "ProgressBar") and theme.has_stylebox("fill", "ProgressBar"), "progress bar styles")


func _test_scene() -> Node:
	print("Test: lookdev scene instantiation")
	var packed := load(SCENE) as PackedScene
	if not _check(packed != null, "lookdev scene loads"):
		return null
	var scene := packed.instantiate()
	if not _check(scene != null, "lookdev scene instantiates"):
		return null
	root.add_child(scene)
	current_scene = scene
	_check(scene.get_node_or_null("WorldEnvironment") is WorldEnvironment, "WorldEnvironment node")
	_check(scene.get_node_or_null("LookdevCamera") is Camera3D, "Camera3D node")
	_check(scene.get_node_or_null("CoastalMoonlight") is DirectionalLight3D, "DirectionalLight3D node")
	_check(scene.get_node_or_null("CoastalRain") is GPUParticles3D, "GPUParticles3D node")
	_check(scene.get_node_or_null("LookdevHUD") is CanvasLayer, "HUD CanvasLayer node")
	_test_wayfinding(scene)
	_test_streetscape(scene)
	_test_street_trees(scene)
	_test_rain(scene)
	return scene


func _test_wayfinding(scene: Node) -> void:
	print("Test: street signs and photo overlay")
	var readout := scene.get_node_or_null("%LookdevReadout") as Label
	_check(readout != null and not readout.text.is_empty(), "camera populates the live HUD")
	var controls := scene.get_node("LookdevHUD/Overlay/Controls") as PanelContainer
	_check(controls.get_node("Cues").get_child_count() == 7, "seven photo controls")
	_check(controls.get_combined_minimum_size().x < 1920, "shortcuts fit the reference viewport")
	var forward := InputMap.action_get_events(&"move_forward")
	var custom := InputEventKey.new()
	custom.physical_keycode = KEY_F4
	InputMap.action_erase_events(&"move_forward")
	InputMap.action_add_event(&"move_forward", custom)
	var cues := preload("res://scenes/ui/photo_cues.gd").new()
	root.add_child(cues)
	_check(cues.get_child(1).get_child(0).text.begins_with("F4/"), "zoom cue follows the binding")
	cues.free()
	InputMap.action_erase_events(&"move_forward")
	for event in forward:
		InputMap.action_add_event(&"move_forward", event)
	var signs := {}
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var material := part.material_override as StandardMaterial3D
		if not material or not material.emission_texture:
			continue
		var path := material.emission_texture.resource_path
		if path.begins_with("res://assets/textures/signs/"):
			signs[path.get_file().get_basename()] = true
	for face in ["route_12", "hotel", "fog_line", "pier_41", "fidi", "hyde", "pacific", "1500"]:
		_check(signs.has(face), "mounted sign face: " + face)
	var displays := get_nodes_in_group(&"street_signs")
	_check(displays.size() == 5, "five displays registered for light spill")
	for display in displays:
		_check(display.get_meta(&"spill_color", null) is Color, "display supplies a light tint")
		_check(display.find_children("*", "OmniLight3D", false, false).size() >= 2, "face and wall illumination")
		var spill := display.get_node_or_null("StreetSpill") as SpotLight3D
		if _check(spill != null, "sign lights the street"):
			_check(spill.light_color == display.get_meta(&"spill_color"), "spill matches sign tint")
	var letters := 0
	for part in scene.get_node("Hotel").get_children():
		if part is MeshInstance3D and part.mesh is TextMesh:
			letters += 1
	_check(letters == 10, "five raised hotel letters with separate lit faces")


func _test_streetscape(scene: Node) -> void:
	_test_street_instancing(scene)
	var car := scene.get_node_or_null("ApexEV") as Node3D
	var shelter := scene.get_node_or_null("StreetFixtures/TransitShelter") as Node3D
	var street := scene.get_node_or_null("RussianHillGrade") as Node3D
	if _check(car != null and shelter != null and street != null, "vehicle, stop and grade"):
		_check(absf(street.to_local(car.global_position).y) < 0.01, "EV rests on the road")
		_check(street.global_basis.y.dot(car.global_basis.y) > 0.9999, "EV follows road pitch")
		_test_tire_contact(car, street)
		_check(absf(street.to_local(shelter.global_position).y - 0.18) < 0.01, "stop sits on sidewalk")
	var shops := scene.get_node_or_null("RussianHillShops")
	if not _check(shops != null and shops.get_child_count() > 0, "street frontages loaded"):
		return
	var live_shop := ResourceLoader.exists("res://scenes/interiors/loft_shop.tscn")
	var loft_count := 0
	for building: Node3D in shops.get_children():
		_test_frontage_materials(building)
		if not building.scene_file_path.ends_with("/warehouse_loft.glb"):
			continue
		loft_count += 1
		var entrance := building.get_child(1) as Node3D
		var real_shop := live_shop and building.position.is_equal_approx(Vector3(11.12, -0.08, -2))
		if real_shop:
			_check(entrance.scene_file_path.ends_with("/loft_shop.tscn"), "east loft has live shop")
			_check(entrance.global_basis.z.is_equal_approx(Vector3.LEFT), "shop faces sidewalk")
			_check(entrance.position.is_zero_approx(), "shop sits at threshold")
		else:
			_check(entrance.scene_file_path.ends_with("/loft_storefront.glb"), "loft has display windows")
			_test_frontage_materials(entrance)
	_check(loft_count > 0, "loft storefronts populated")
	var panes := shops.get_child(0).find_children("*", "SpotLight3D", false, false)
	_check(panes.size() == 2, "near storefront casts light from both panes")
	for pane: SpotLight3D in panes:
		_check(pane.shadow_enabled and pane.distance_fade_enabled, "shop shadows fade with distance")
		var direction := -pane.basis.z
		_check(direction.y < 0.0 and direction.z > 0.0,
			"window spill projects down and out toward the sidewalk")
	for mount in ["Hotel", "Transit", "Diner", "Pier"]:
		_check(scene.has_node("FacadeMounts/" + mount), mount + " sign support installed")


func _test_street_instancing(scene: Node) -> void:
	var parts := Node3D.new()
	var size := Vector3(0.25, 4.0, 0.1)
	var trim: MeshInstance3D = scene._box(parts, Vector3.ZERO, size, scene.silver)
	var rail: MeshInstance3D = scene._box(parts, Vector3.ZERO, Vector3.ONE, scene.dark_metal)
	_check(trim.mesh == rail.mesh and trim.material_override != rail.material_override,
		"trim shares geometry but keeps its own finish")
	_check((trim.transform * trim.get_aabb()).size.is_equal_approx(size), "trim dimensions in metres")
	var base: MeshInstance3D = scene._box(parts, Vector3.ZERO, size, scene.concrete)
	_check(base.mesh.size == size and base.scale == Vector3.ONE, "triplanar mapping keeps local dimensions")
	var shader_box: MeshInstance3D = scene._box(parts, Vector3.ZERO, size, ShaderMaterial.new())
	_check(shader_box.mesh.size == size and shader_box.scale == Vector3.ONE, "shader keeps local vertices")
	var post: MeshInstance3D = scene._cylinder(parts, Vector3.ZERO, 0.3, 4.0, scene.silver, 12)
	var bolt: MeshInstance3D = scene._cylinder(parts, Vector3.ZERO, 0.03, 0.02, scene.silver, 12)
	var pin: MeshInstance3D = scene._cylinder(parts, Vector3.ZERO, 0.03, 0.02, scene.silver, 6)
	_check(post.mesh == bolt.mesh and bolt.mesh != pin.mesh, "cylinder batches respect tessellation")
	_check((post.transform * post.get_aabb()).size.is_equal_approx(Vector3(0.6, 4.0, 0.6)),
		"post dimensions survive reuse")
	var end := Vector3(4.0, 0.82, -0.4)
	scene._link(parts, Vector3.ZERO, end, 0.024, scene.dark_metal)
	var wire := parts.get_child(-1) as MeshInstance3D
	_check((wire.transform * (Vector3.UP * 0.5)).is_equal_approx(end), "rotated cable reaches its anchor")
	var lamp: MeshInstance3D = scene._sphere(parts, Vector3.ZERO, size, scene.red_light)
	var lens: MeshInstance3D = scene._sphere(parts, Vector3.ZERO, Vector3.ONE, scene.glass)
	_check(lamp.mesh == lens.mesh and lamp.scale == size, "shared spheres retain separate dimensions")
	parts.free()


func _test_frontage_materials(building: Node) -> void:
	var facade := building.get_child(0) as MeshInstance3D
	if not _check(facade != null, "frontage mesh loaded"):
		return
	for surface in facade.mesh.get_surface_count():
		_check(facade.get_surface_override_material(surface) != null,
			"finish assigned to " + facade.mesh.surface_get_material(surface).resource_name)


func _test_street_trees(scene: Node) -> void:
	var variants := {}
	var trees := scene.get_node("StreetFixtures").find_children("StreetTree*", "MeshInstance3D", false, false)
	_check(trees.size() == 12, "each curb planting has a tree")
	for tree: MeshInstance3D in trees:
		_check(tree.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "tree casts shadows")
		var mesh := tree.mesh as ArrayMesh
		if not _check(mesh != null and mesh.get_surface_count() == 2, "bark and foliage surfaces"):
			continue
		var leaves := tree.get_active_material(1) as ShaderMaterial
		if not _check(leaves != null, "leaf shader assigned"):
			continue
		for texture in [&"leaf_map", &"normal_map", &"arm_map"]:
			_check(leaves.get_shader_parameter(texture) is Texture2D, "leaf PBR texture: " + texture)
		_check(leaves.get_shader_parameter("metallic_factor") == 0.0, "leaves are nonmetallic")
		_check(mesh.surface_get_array_index_len(1) >= 30000, "at least 10,000 close foliage triangles")
		variants[mesh] = true
	_check(variants.size() >= 8, "four crown profiles plus four sign-clearance variants")


func _test_tire_contact(car: Node3D, street: Node3D) -> void:
	var tires := [INF, INF, INF, INF]
	for part in car.find_children("*", "MeshInstance3D", true, false):
		var mesh := (part as MeshInstance3D).mesh
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material == null or material.resource_name != "Tiretread":
				continue
			var hub := car.to_local(part.global_position)
			var wheel := int(hub.x > 0.0) + 2 * int(hub.z > 0.0)
			for point in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				tires[wheel] = minf(tires[wheel], street.to_local(part.to_global(point)).y)
	for height in tires:
		_check(height >= -0.02 and height <= 0.0, "tire tread meets grade within 20 mm")


func _test_rain(scene: Node) -> void:
	var rain := scene.get_node_or_null("CoastalRain") as GPUParticles3D
	var road := scene.get_node_or_null("RussianHillGrade/Asphalt") as MeshInstance3D
	if not _check(road != null and rain != null, "rain and road are present"):
		return
	_check(rain.global_transform.is_equal_approx(road.global_transform), "rain targets the road grade")
	_check(rain.amount == 44 * 148 and rain.local_coords, "one particle per road rain cell")
	_check(road.layers == 2 and rain.layers == 2, "road and rain excluded from mirror camera")
	var surface := road.material_override as ShaderMaterial
	if not _check(surface != null, "asphalt uses a shader material"):
		return
	_check(surface.get_shader_parameter("wetness") == 1.0, "dusk starts with wet asphalt")
	rain.hide()
	_check(surface.get_shader_parameter("wetness") == 0.0, "dry weather disables road water")
	rain.show()
	_check(surface.get_shader_parameter("wetness") == 1.0, "rain restores road water")


func _test_tuning(scene: Node) -> void:
	print("Test: deterministic tuning state and live lookdev controls")
	var lab := root.get_node_or_null("TuningLab")
	if not _check(lab != null and lab.has_method("apply_tuning"), "TuningLab autoload"):
		return
	if scene == null:
		return
	var camera := scene.get_node_or_null("LookdevCamera") as CameraScript
	var world := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not _check(camera != null and world != null, "live tuning adapters"):
		return
	var before: Dictionary = lab.get_state()
	_check(lab.apply_tuning({}) and lab.get_state() == before, "empty tune is a no-op")
	var changes := {
		"camera": {"preset": "wet_reflection", "fov": 65.0, "shake": 0.42, "motion_blur": 0.35},
		"environment": {"preset": "sf_golden_optimism", "exposure": 1.55, "fog_density": 0.038, "bloom": 0.17},
		"vehicle": {"suspension_stiffness": 62.0, "drift_grip": 0.7, "boost_force": 3000.0},
		"character": {"pose": "walk", "speed": 7.0},
	}
	_check(lab.apply_tuning(changes), "apply all four groups")
	var state: Dictionary = lab.get_state()
	_check(camera.active_shot == &"wet_reflection" and is_equal_approx(camera.fov, 65.0), "camera preset and FOV applied")
	_check(is_equal_approx(camera.trauma, 0.42) and is_equal_approx(camera.motion_blur, 0.35), "camera shake and blur applied")
	_check(camera.active_environment == &"sf_golden_optimism", "environment preset applied")
	_check(is_equal_approx(world.environment.tonemap_exposure, 1.55), "live exposure applied")
	_check(is_equal_approx(world.environment.volumetric_fog_density, 0.038), "live fog density applied")
	_check(is_equal_approx(world.environment.glow_bloom, 0.17), "live bloom applied")
	_check(state.vehicle == changes.vehicle and state.character == changes.character, "vehicle and character tuning saved")
	_check(lab.apply_tuning(changes) and lab.get_state() == state, "repeating tuning is deterministic")
	_check(not lab.apply_tuning({"camera": {"fov": 72}, "environment": {"preset": "unknown"}}), "rejects invalid preset")
	_check(not lab.apply_tuning({"camera": {"shake": true}}), "rejects non-numeric shake")
	_check(not lab.apply_tuning({"character": {"pose": ""}}), "rejects empty pose")
	_check(lab.get_state() == state, "invalid settings do not partially apply")
	_check(lab.apply_tuning({"camera": {"preset": "hero_street"}}) and is_equal_approx(camera.fov, 52.0), "preset resets custom FOV")


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _test_photo_controls(scene: Node) -> void:
	print("Test: photo controls, weather and live lab readings")
	var camera := scene.get_node("LookdevCamera") as CameraScript
	var rain := scene.get_node("CoastalRain") as GPUParticles3D
	var pavement := scene.get_node("RussianHillGrade/EastWalk").material_override as ShaderMaterial
	var hud := scene.get_node("LookdevHUD") as CanvasLayer
	var lab := root.get_node("TuningLab")
	_check(not rain.visible and not rain.emitting, "lab golden hour stops rain")
	_check(not pavement.get_shader_parameter("wet"), "dry preset clears pavement film")
	_press(&"pause")
	_check(rain.visible and rain.emitting, "reset restores dusk rain")
	_check(pavement.get_shader_parameter("wet"), "rain restores pavement film")
	_check(camera.motion_blur == 0.0 and hud.visible, "reset clears effects and restores HUD")
	_press(&"move_left")
	_check(lab.get_state().environment.preset == "sf_golden_optimism", "previous weather wraps")
	_check(not rain.visible and not rain.emitting, "keyboard golden hour stops rain")
	_press(&"move_right")
	_check(rain.visible and rain.emitting, "next weather wraps to rainy dusk")
	for shot in [&"skyline_low", &"wet_reflection", &"overhead_block", &"transit_shelter", &"rooftop", &"hero_street"]:
		_press(&"camera_toggle_mode")
		_check(lab.get_state().camera.preset == String(shot), "keyboard camera " + shot)
	_press(&"toggle_hud")
	_check(not hud.visible, "HUD hides for capture")
	_press(&"toggle_tuning_lab")
	_check(hud.visible and camera.hud_readout.text.contains("FOV"), "lab readout reveals HUD")
	_press(&"jump")
	_check(lab.get_state().camera.shake == 1.0, "live shake impulse")
	camera._process(1.0)
	_check(lab.get_state().camera.shake == 0.0, "lab reports settled shake")
	Input.action_press("move_forward")
	camera._process(0.5)
	Input.action_release("move_forward")
	_check(is_equal_approx(camera.fov, 36.0), "zoom in")
	Input.action_press("move_back")
	camera._process(0.5)
	Input.action_release("move_back")
	_check(is_equal_approx(camera.fov, 52.0), "zoom out")


func _test_sound(scene: Node) -> void:
	print("Test: live street audio, spatial cues, rain cover and dry weather")
	var sound := scene.get_node_or_null("StreetSound")
	if not _check(sound != null, "street sound installed"):
		return
	var camera := scene.get_node("LookdevCamera") as CameraScript
	var bell := sound.get_node("CableCar") as AudioStreamPlayer3D
	var music := sound.get_node("Rooftop") as AudioStreamPlayer3D
	await create_timer(0.6).timeout
	for player in sound.get_children():
		_check(player.playing and player.stream.loop, "active loop: " + player.name)
	var patrol := scene.get_node_or_null("SFPDPatrolDrone/PatrolSound") as AudioStreamPlayer3D
	_check(patrol != null and patrol.playing and patrol.stream.loop, "motor follows the patrol drone")
	_check(AudioServer.get_bus_peak_volume_left_db(0, 0) > -60.0, "street mix reaches Master")
	_check(camera.to_local(bell.global_position).x < 0.0, "uphill bell to the left")
	_check(camera.to_local(music.global_position).x > 0.0, "rooftop beat to the right")
	var outside: float = sound.pavement.volume_linear
	_check(outside > 0.0 and sound.sheltered.volume_linear < 0.001, "exposed rain")
	camera.apply_camera_preset(&"transit_shelter")
	sound._process(0.1)
	_check(sound.pavement.volume_linear < outside and sound.sheltered.volume_linear > 0.0, "cover crossfade")
	sound._process(0.5)
	_check(sound.sheltered.volume_linear > sound.pavement.volume_linear, "rain on metal canopy")
	camera.global_position.x += 1.5
	sound._process(0.5)
	_check(is_equal_approx(sound.pavement.volume_linear, outside), "beside shelter is exposed")
	camera.apply_camera_preset(&"transit_shelter")
	sound._process(0.5)
	_check(sound.sheltered.volume_linear > sound.pavement.volume_linear, "back under shelter")
	camera.global_position.y += 2.0
	sound._process(0.5)
	_check(is_equal_approx(sound.pavement.volume_linear, outside), "above canopy is exposed")
	camera.apply_camera_preset(&"rooftop")
	_check(camera.global_position.distance_to(music.global_position) < music.unit_size, "local rooftop music")
	camera.apply_environment_preset(&"sf_golden_optimism")
	sound._process(0.6)
	_check(sound.pavement.volume_linear < 0.001 and sound.sheltered.volume_linear < 0.001, "both rain layers off")
	_check(music.playing and bell.playing, "dry weather keeps spatial cues")


func _test_replay() -> void:
	print("Test: Lab camera replay, threshold pairs and RGB regression metrics")
	var route := preload("res://scripts/lab/replay_route.gd").new()
	var street: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/street_replay.json"))
	_check(route.compile(street) and ResourceLoader.exists(street.scene), "street replay example")
	var plan := {
		"scene": "res://room.tscn", "seed": 12, "exposure": 1.0, "fov": 55.0, "stride": 2,
		"path": [
			{"name": "start", "position": [0, 1, 3], "target": [0, 1, 0]},
			{"name": "end", "position": [3, 1, 3], "target": [3, 1, 0], "frames": 3},
		],
		"probes": [{"name": "door", "position": [0, 1, 0], "direction": [0, 0, -2]}],
	}
	if not _check(route.compile(plan) and route.frames.size() == 12, "two passes and two pairs"):
		return
	var frames := route.frames.duplicate(true)
	_check(frames[1].pose.origin.is_equal_approx(Vector3(1, 1, 3)), "linear motion")
	_check(not frames[1].capture and frames[2].capture and frames[3].capture, "stride retains endpoints")
	for i in 4:
		var reverse: Dictionary = frames[7 - i]
		_check(reverse.pose.origin == frames[i].pose.origin and reverse.capture == frames[i].capture, "reverse path")
		_check(reverse.pose.basis.z.is_equal_approx(-frames[i].pose.basis.z), "reverse view")
	var step: Vector3 = frames[9].pose.origin - frames[8].pose.origin
	_check(absf(step.z + 0.00001) < 0.00000001, "10 micrometer gap")
	_check(frames[8].pose.basis == frames[9].pose.basis, "paired orientation")
	_check(frames[10].pose.origin == frames[9].pose.origin and frames[11].pose.origin == frames[8].pose.origin,
			"cross back in reverse order")
	_check(frames[10].pose.basis.z == -frames[9].pose.basis.z, "exit facing")
	_check(route.compile(plan) and frames == route.frames, "deterministic recompile")
	for bad in [{"stride": 0}, {"seed": 0.5}, {"path": [], "probes": []}, {"scene": "../other.tscn"}]:
		_check(not route.compile(plan.merged(bad, true)), "invalid replay input")
	plan.probes[0].position = [0, 1, 10000]
	_check(not route.compile(plan), "reject threshold gap lost to float precision")
	plan.probes[0].gap_m = 0.01
	_check(route.compile(plan), "larger gap at district scale")
	plan.path[1].target = [3, 1, 3]
	_check(not route.compile(plan), "reject degenerate view")

	var replay := preload("res://scripts/lab/replay.gd")
	var rig := Node.new()
	var child := Node.new()
	rig.add_child(child)
	for node in [rig, child]:
		node.set_physics_process(true)
		node.set_process(true)
	replay.stop_physics(rig)
	_check(not rig.is_physics_processing() and not child.is_physics_processing(), "pause probe physics")
	_check(child.is_processing(), "keep view-dependent updates during probes")
	rig.free()
	var mirror := SubViewport.new()
	root.add_child(mirror)
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	camera.environment.ssr_enabled = true
	camera.environment.volumetric_fog_temporal_reprojection_enabled = true
	mirror.add_child(camera)
	camera.make_current()
	replay.configure_view(mirror, ["ssr"], false)
	_check(not camera.environment.ssr_enabled, "effect switch reaches mirror override")
	_check(camera.environment.volumetric_fog_temporal_reprojection_enabled, "normal mirror history")
	replay.configure_view(mirror, [], true)
	_check(not camera.environment.volumetric_fog_temporal_reprojection_enabled, "freeze probe mirror history")
	mirror.free()
	var pixel := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	pixel.fill(Color.BLACK)
	var other := pixel.duplicate() as Image
	_check(replay.rgb_rmse(pixel, other) == 0.0, "matched RGB frames")
	other.fill(Color.WHITE)
	_check(is_equal_approx(replay.rgb_rmse(pixel, other), 255.0), "full-scale RGB change")
	var sample := {"tick": 1, "exposure": 1.10000002384186}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(sample, "", true, true))
	_check(replay.matches(saved, sample), "manifest round trip")
	_check(not replay.matches(saved, sample.merged({"tick": 2}, true)), "reject mismatched frame")


func _test_assets() -> void:
	print("Test: texture, panorama and CC0 credit files")
	_check(FileAccess.file_exists("res://assets/CREDITS.md"), "CC0 credits exist")
	_check(ResourceLoader.exists("res://assets/hdri/sf_night_sky.hdr"), "night panorama imports")
	for material in TEXTURE_FILES:
		for filename in TEXTURE_FILES[material]:
			var path := "res://assets/textures/%s/%s" % [material, filename]
			_check(ResourceLoader.exists(path), "imported map " + path)


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + label)
	return condition
