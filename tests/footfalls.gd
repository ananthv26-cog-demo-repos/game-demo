extends SceneTree
## For a real-time capture, omit --fixed-fps and pass -- /tmp/footsteps.wav.

const Resident := preload("res://scripts/npc/resident.gd")
const Crowd := preload("res://scripts/npc/crowd.gd")
const Terrain := preload("res://scenes/world/terrain.gd")

var failures := 0
var heard: Array[String] = []
var last: AudioStreamPlayer3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _listen(mix: RefCounted, frames: int) -> void:
	for i in frames:
		await physics_frame
		if mix._voices.size() == 2 and not mix._voices.front().stream:
			_check(false, "both spatial sources used by the second step")
		if mix._voices.is_empty() or mix._voices.back() == last:
			continue
		last = mix._voices.back()
		var clip: String = last.stream.resource_path.get_file().get_basename()
		heard.append(clip.left(-1) if clip.right(1).is_valid_int() else clip)
		_check(last.top_level and not last.stream.stereo, "mono source stays at contact")


func _run() -> void:
	var bay := preload("res://scenes/player/bay_test.tscn").instantiate()
	root.add_child(bay)
	current_scene = bay
	var player := bay.get_node("Player")
	player.position.z = 11
	var steps: RefCounted = player._footfalls
	await _listen(steps, 20)
	_check(heard.is_empty(), "silent while standing")
	var ground: Node = player.get_slide_collision(0).get_collider()
	for tag in [&"oak_floor", &"boat_dock"]:
		ground.add_to_group(tag)
		var kind: StringName = steps._surface(player, player.global_position)
		_check(kind == (&"wood" if tag == &"oak_floor" else &"metal"), "contact on " + tag)
		ground.remove_from_group(tag)
	var recorder := AudioEffectRecord.new()
	var slot := AudioServer.get_bus_effect_count(0)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		AudioServer.add_bus_effect(0, recorder)
		recorder.set_recording_active(true)

	var person := Resident.new()
	person.configure(Crowd.STREET[3])
	person.position = player.position + Vector3(-2, 0.05, 0)
	bay.add_child(person)
	person.destination = person.home + Vector3.FORWARD * 4
	person._pause = 0
	await _listen(person._visual._footfalls, 108)
	_check(heard.size() >= 2 and last.global_position.x < -1, "passing resident to the left")
	_check(heard.count("sole") == heard.size(), "pedestrians scuff rather than strike the paving")
	_check(last != null and last.volume_db < -21 and last.unit_size <= 1.8 and last.max_distance <= 8,
		"pedestrian steps stay local and below passing traffic")
	person.free()
	heard.clear()
	last = null
	Input.action_press("move_forward")
	await _listen(steps, 120)
	_check(heard.count("paving") in [4, 5], "player walk cadence")
	_check(steps._voices[0].stream != steps._voices[1].stream, "no consecutive sample repeats")
	Input.action_press("crouch")
	await _listen(steps, 60)
	_check(last.volume_db < -12, "quieter crouch")
	Input.action_release("crouch")
	Input.action_press("jump")
	await _listen(steps, 8)
	Input.action_release("jump")
	_check(last.pitch_scale > 1.1, "takeoff")
	heard.clear()
	await _listen(steps, 28)
	_check(heard.is_empty(), "no midair steps")
	await _listen(steps, 15)
	_check(heard.size() == 1 and last.pitch_scale < 0.85, "single heavy landing")
	Input.action_press("sprint")
	heard.clear()
	await _listen(steps, 68)
	_check(heard.size() >= 4 and last.volume_db > -7, "faster, louder sprint")
	await _listen(steps, 140)
	_check(player.is_swimming() and heard.has("wade") and heard.count("plunge") == 1, "water entry")
	_check(heard.has("stroke"), "arm strokes replace footsteps")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _listen(steps, 50)
	heard.clear()
	await _listen(steps, 60)
	_check(heard.is_empty(), "no strokes while floating")
	if args.size() > 0:
		recorder.set_recording_active(false)
		var recording := recorder.get_recording()
		AudioServer.remove_bus_effect(0, slot)
		_check(recording.data.size() > 0 and recording.save_to_wav(args[0]) == OK, "save audio")
	player.position = Vector3(0, -1.8, -3.5)
	player.velocity = Vector3.ZERO
	await _listen(steps, 30)
	var ramp: Node = player.get_slide_collision(0).get_collider()
	ramp.add_to_group(&"oak_floor")
	player.velocity = Vector3.FORWARD * 1.5
	player.move_and_slide()
	_check(player.is_on_floor() and player.get_slide_collision_count() == 0, "floor snapped downhill")
	_check(steps._surface(player, player.position) == &"wood", "snap keeps the ramp material")
	heard.clear()
	Input.action_press("jump")
	await _listen(steps, 3)
	Input.action_release("jump")
	_check(heard == ["wade"] and not player.is_on_floor(), "wet takeoff overrides ramp material")
	var tile := Terrain.Tile.new(Vector2i.ZERO)
	root.add_child(tile)
	_check(tile.is_turf(Vector3(-6620, 0, -1240)) and not tile.is_turf(Vector3.ZERO), "field vs city")
	tile.free()
	bay.free()
	print("Spatial footsteps: %d failures" % failures)
	quit(int(failures > 0))
