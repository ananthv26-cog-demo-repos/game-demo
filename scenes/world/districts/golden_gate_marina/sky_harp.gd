extends Node3D

const FINISH := preload("res://scripts/water/launch_model.gd")
var prompt := Label.new()
var song := AudioStreamPlayer3D.new()
var sphere := MeshInstance3D.new()
var flock := MultiMeshInstance3D.new()
var halo := OmniLight3D.new()
var elapsed := 0.0
var glow := FINISH.finish(Color("46e6f2"), true)


func setup(meshes: Dictionary) -> void:
	# The orrery and kites move every rendered frame, not on the physics tick.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	sphere.mesh = meshes.Orrery
	add_child(sphere)
	flock.multimesh = MultiMesh.new()
	flock.multimesh.mesh = meshes.Kite
	flock.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	flock.multimesh.instance_count = 168
	flock.layers |= preload("lagoon.gd").REFLECTED
	flock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.emission_energy_multiplier = 2.0
	flock.material_override = glow
	flock.hide()
	add_child(flock)
	song.stream = preload("res://assets/audio/sky_harp.ogg")
	song.position.y = 1.7
	song.unit_size = 9
	song.max_distance = 62
	add_child(song)
	halo.position.y = 2.62
	halo.light_color = Color("46e6f2")
	halo.omni_range = 9
	halo.distance_fade_enabled = true
	halo.distance_fade_begin = 40
	add_child(halo)
	var hud := CanvasLayer.new()
	hud.layer = 4
	add_child(hud)
	hud.add_child(prompt)
	prompt.add_to_group(&"exclusive_interact_prompt")
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position.y -= 230
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.add_theme_font_override("font", preload("res://assets/fonts/roboto/Roboto-Black.ttf"))
	prompt.add_theme_font_size_override("font_size", 26)
	prompt.add_theme_constant_override("outline_size", 9)
	prompt.hide()
	process_mode = Node.PROCESS_MODE_INHERIT


func _near() -> bool:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	return player and not get_parent().world.is_map_open() and player.is_visible_in_tree() \
		and player.get("controls_enabled") == true and not player.has_meta("active_vehicle") \
		and player.global_position.distance_to(global_position) < 3.6


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or not _near():
		return
	get_viewport().set_input_as_handled()
	elapsed = 0.0
	flock.visible = not flock.visible
	if flock.visible and DisplayServer.get_name() != "headless":
		song.play()
	else:
		song.stop()


func _process(delta: float) -> void:
	prompt.visible = _near()
	prompt.text = "E    Silence the sky harp" if flock.visible else "E    Play the sky harp"
	sphere.rotate_y(delta * (1.6 if flock.visible else 0.36))
	halo.light_energy = 1.1
	if not flock.visible:
		return
	elapsed += delta
	if elapsed >= 19:
		flock.hide()
		return
	var beat := elapsed * TAU / 3.6
	halo.light_energy = 6.0 + 3.0 * cos(beat * 4)
	halo.light_color = Color("46e6f2").lerp(Color("ffa045"), 0.5 + 0.5 * sin(beat))
	glow.emission = halo.light_color
	for i in flock.multimesh.instance_count:
		var t := i / float(flock.multimesh.instance_count)
		var angle := beat + 13.0 * t + (i % 3) * TAU / 3
		var rise := smoothstep(0, 3, elapsed - t) * (1.0 - smoothstep(15, 19, elapsed + t))
		var radius := rise * (4 + 7 * t + 1.3 * sin(angle * 3 + beat))
		var y := 1.66 + rise * (1.4 + 13 * t + 1.7 * sin(beat + t * 9))
		var at := Vector3(radius * cos(angle), y, radius * sin(angle))
		var basis := Basis.from_euler(Vector3(0.55 * sin(i + elapsed * 7), -angle, 0))
		flock.multimesh.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * maxf(0.001, 0.42 * rise)), at))
