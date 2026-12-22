extends Node3D

signal encore_changed(active: bool)

const FOG := {"title": "Fog Bank", "bpm": 84, "color": "4bd8dc", "clip": preload("res://assets/audio/fog_bank.ogg")}
const HOUSE := {"title": "After Hours", "bpm": 120, "color": "ff745a", "clip": preload("res://assets/audio/rooftop.ogg")}
const LIVE := {"title": "Blackout '79", "bpm": 96, "color": "ffb548", "clip": preload("res://assets/audio/blackout.ogg")}
const XAN := {"title": "Last BART", "bpm": 128, "color": "ef55ff", "clip": preload("res://assets/audio/last_bart.ogg")}

var luna := false
var _sleeves := [FOG, HOUSE]
var _memory := {}
var _platter := Node3D.new()
var _glow := OmniLight3D.new()
var _title := Label3D.new()
var _hint := Label3D.new()
var _music := AudioStreamPlayer3D.new()
var _previous := AudioStreamPlayer3D.new()
var _service := AudioStreamPlayer3D.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _duck_db := 0.0
var _mix := 0.0
var _fade := 0.0
var _side := 0


func _ready() -> void:
	add_to_group(&"room_activity")
	_platter.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_platter)
	preload("res://scenes/interiors/record_cabinet.gd").new(self).build(_platter)
	_glow.position = Vector3(0, 1.85, 0.95)
	_glow.omni_range = 3.4
	_glow.light_energy = 0
	_glow.light_volumetric_fog_energy = 0.12
	add_child(_glow)
	for label in [_title, _hint]:
		label.font = preload("res://assets/fonts/roboto/Roboto-Black.ttf")
		label.font_size = 56
		label.outline_size = 9
		add_child(label)
	_title.position = Vector3(0, 2.06, 0.32)
	_title.pixel_size = 0.0025
	_hint.position = Vector3(0, 2.53, 0.52)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.pixel_size = 0.0023
	_hint.hide()
	_music.position = Vector3(0, 1.1, 0.46)
	_previous.position = _music.position
	_service.position = transform.affine_inverse() * Vector3(-0.9, 1.34, -6.2)
	_service.stream = preload("res://assets/audio/bar_service.ogg")
	for sound in [_music, _previous, _service]:
		sound.unit_size = 4
		sound.max_distance = 16
		sound.max_db = -4
		sound.volume_db = -80
		add_child(sound)


func host(memory: Dictionary) -> void:
	_memory = memory
	if luna:
		_sleeves = [HOUSE, FOG]
	if _memory.get("unlocked", false):
		_sleeves.append(XAN if luna else LIVE)
	for id in ["Jo", "Mina", "Ren", "Sal"]:
		var regular := get_parent().get_node_or_null(id)
		if regular:
			regular.conversation = _chat
			if regular.voice:
				_voices.append(regular.voice)
	_cue(_memory.get("side", 0))
	if DisplayServer.get_name() != "headless":
		_service.play()


func _chat(id: StringName, greeting: String) -> String:
	match id:
		&"Jo":
			_memory.introduced = true
			if _side == 2:
				return "I taped it on a borrowed deck. Didn't think anyone kept a copy."
			return "Ask Mina for Xan's encore. Tell her Jo sent you." if luna else "Ask Mina about the blackout show. Say Jo sent you."
		&"Mina":
			if not _memory.get("introduced", false):
				return "Jo taped our last gig. Go ask about it."
			if _side == 2:
				return "Xan played this till the last train. We walked home." if luna else "We ran those keys off a cab battery till sunrise."
			if not _memory.get("unlocked", false):
				_memory.unlocked = true
				_sleeves.append(XAN if luna else LIVE)
			_memory.request = true
			return "Play Last BART on the jukebox to send it upstairs." if luna else "I cued the blackout tape. Hit the jukebox on the right."
		&"Ren":
			if _side == 2:
				return "Okay, one more song. Then I really have to go."
		&"Sal":
			if not _memory.get("introduced", false):
				return "Jo's got the story behind that jukebox."
	return greeting


func can_interact(player: Node3D) -> bool:
	var local := to_local(player.global_position)
	return is_visible_in_tree() and local.z > 0.3 and local.length() <= 1.82


func _next() -> int:
	return 2 if _memory.get("request", false) else (_side + 1) % _sleeves.size()


func prompt(active: bool) -> void:
	_hint.visible = active
	if active:
		var tip := "Ask Mina for side C" if _memory.get("introduced", false) else "Ask Jo for side C"
		if _sleeves.size() == 3:
			tip = "Live on the roof" if luna and _side == 2 else "Side C unlocked"
		_hint.text = "E   /   Play %s\n%s" % [_sleeves[_next()].title, tip]


func interact(_player: Node3D) -> void:
	_cue(_next())
	_memory.request = false
	_memory.side = _side
	prompt(true)


func _cue(side: int) -> void:
	_side = side
	var record: Dictionary = _sleeves[side]
	_title.text = "%s   /   %s" % ["ABC"[side], record.title.to_upper()]
	_glow.light_color = Color(record.color)
	_title.modulate = _glow.light_color
	var current := _music
	_music = _previous
	_previous = current
	_music.volume_db = -80
	_fade = 0
	_music.stream = record.clip
	if luna:
		encore_changed.emit(side == 2)
	if DisplayServer.get_name() != "headless":
		_music.play()


func _process(delta: float) -> void:
	if not _music.stream:
		return
	_mix = move_toward(_mix, 1.0 if is_visible_in_tree() else 0.0, delta * 2.5)
	_fade = move_toward(_fade, 1.0, delta * 2.5)
	var speaking := false
	for voice in _voices:
		if is_instance_valid(voice) and voice.playing:
			speaking = true
			break
	_duck_db = move_toward(_duck_db, -9.0 if speaking else 0.0, delta * (110 if speaking else 18))
	# Near the jukebox, positional gain can otherwise undo the volume change.
	_music.max_db = -4 + _duck_db
	_previous.max_db = -4 + _duck_db
	_service.max_db = -4 + _duck_db
	if _previous.playing:
		_previous.volume_db = linear_to_db(maxf(0.0001, _mix * (1.0 - _fade) * 0.56)) + _duck_db
		if _fade == 1.0:
			_previous.stop()
	_music.volume_db = linear_to_db(maxf(0.0001, _mix * _fade * 0.56)) + _duck_db
	_service.volume_db = linear_to_db(maxf(0.0001, _mix * 0.68)) + _duck_db
	if _mix == 0:
		return
	var time := _music.get_playback_position()
	_platter.rotation.z = -time * TAU * 33.33 / 60.0
	var phase := fmod(time * float(_sleeves[_side].bpm) / 60.0, 1.0)
	_glow.light_energy = 1.4 + 1.2 * pow(1.0 - phase, 3)
