extends "listening_bar.gd"
## godot --fixed-fps 60 --script res://tests/luna_reload.gd

const LAST_BART := preload("res://assets/audio/last_bart.ogg")
const DEFAULT_SET := preload("res://assets/audio/luna_set.wav")
const JUKEBOX := Vector3(3.45, 0.1, -4.39)
const ROOF := Vector3(2, 8.1, -2.5)


func _visit(_mission: bool, site: String) -> void:
	var deck := bar.get_node("Room/Jukebox")
	_check_set(DEFAULT_SET, 120)
	await _move(Vector3(0, 0.1, -2.5), -2, -3.3)
	_press()
	_check(deck._memory.get("introduced", false), "Jo introduces Mina")
	await _move(Vector3(-1.48, 0.1, -4.47), -0.98, -5.4)
	_press()
	_check(deck._next() == 2, "Mina cues the encore")
	await _move(JUKEBOX, 4.38, -4.84)
	_press()
	_check(deck._music.stream == LAST_BART, "player selects Last BART")
	_check_set(LAST_BART, 128)
	if DisplayServer.get_name() != "headless":
		await _ticks(150)
		_check(deck._music.playing and deck._music.get_playback_position() > 0, "jukebox playing")
	await _move(ROOF, 7, -7)
	_check(not bar.has_node("Room"), "leaving the bar unloads the jukebox")
	_check_set(LAST_BART, 128)
	await _watch_floor()
	if not await _round_trip(site):
		return
	_check_set(LAST_BART, 128)
	await _watch_floor()
	await _move(JUKEBOX, 4.38, -4.84)
	deck = bar.get_node("Room/Jukebox")
	_check(deck._side == 2 and deck._music.stream == LAST_BART, "jukebox still on Last BART")
	if DisplayServer.get_name() != "headless":
		await _ticks(120)
	_press()
	_check(deck._side == 0, "player changes records")
	_check_set(DEFAULT_SET, 120)
	if await _round_trip(site):
		_check_set(DEFAULT_SET, 120)
		await _watch_floor()


func _move(at: Vector3, x: float, z: float) -> void:
	player.position = bar.to_global(at)
	player.velocity = Vector3.ZERO
	await _face(x, z)
	await _ticks(24)


func _round_trip(site: String) -> bool:
	var roof := bar.to_global(ROOF)
	var away := Vector2(-2150, 700)
	player.position = Vector3(away.x, world.ground_height(away) + 0.1, away.y)
	await _ticks(30 if DisplayServer.get_name() == "headless" else 180)
	_check(not world.has_node("Districts/soma_mission") and not is_instance_valid(bar),
		"Mission unloaded downtown")
	player.position = roof
	player.velocity = Vector3.ZERO
	var deadline := Time.get_ticks_msec() + 90000
	while not is_instance_valid(bar) and Time.get_ticks_msec() < deadline:
		await process_frame
		bar = world.get_node_or_null("Districts/" + site + "/Bar")
	_check(is_instance_valid(bar), "Sixteenth reloaded")
	if not is_instance_valid(bar):
		return false
	await _move(ROOF, 7, -7)
	_check(not bar.has_node("Room"), "back on the roof before the jukebox loads")
	return true


func _check_set(clip: AudioStream, bpm: float) -> void:
	var site := bar.get_parent()
	_check(site._music.stream == clip and site._bpm == bpm,
		"roof plays %s at %d BPM (actual %s, %d)" % [clip.resource_path.get_file(), bpm,
			site._music.stream.resource_path.get_file(), site._bpm])


func _watch_floor() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var site := bar.get_parent()
	var dancer := site.get_node("Jules/Visual") as Node3D
	var energy: Array[float] = []
	var height: Array[float] = []
	var start: float = site._music.get_playback_position()
	for i in 300:
		await RenderingServer.frame_post_draw
		energy.append(site._beat.light_energy)
		height.append(dancer.position.y)
	_check(site._music.playing and site._music.get_playback_position() != start, "roof audio advances")
	_check(energy.max() - energy.min() > 4, "dance floor light pulses")
	_check(height.max() - height.min() > 0.02, "Jules dances")
