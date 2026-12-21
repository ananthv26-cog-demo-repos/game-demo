extends SceneTree


func _initialize() -> void:
	_record.call_deferred()


func _record() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass the output WAV path after --")
		quit(1)
		return
	var scene := preload("res://scenes/test/lookdev_sf_dusk.tscn").instantiate()
	var recorder := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, recorder)
	root.add_child(scene)
	current_scene = scene
	var camera := scene.get_node("LookdevCamera")
	recorder.set_recording_active(true)
	for shot in [&"hero_street", &"transit_shelter", &"overhead_block", &"rooftop", &"hero_street"]:
		camera.apply_camera_preset(shot)
		await create_timer(4.0).timeout
	camera.apply_environment_preset(&"sf_golden_optimism")
	await create_timer(4.0).timeout
	recorder.set_recording_active(false)
	var recording := recorder.get_recording()
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	scene.queue_free()
	await create_timer(0.12).timeout
	var result := recording.save_to_wav(args[0])
	print("Stereo street capture: %.2f s, %s" % [recording.get_length(), error_string(result)])
	quit(result)
