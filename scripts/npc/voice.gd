extends AudioStreamPlayer3D
## One spatial channel per speaker. Unrecorded reactions interrupt the previous line.

var recordings: Dictionary


func _init(lines: Dictionary) -> void:
	recordings = lines
	position.y = 1.55
	unit_size = 8.0
	max_distance = 26.0
	max_db = 0.0
	attenuation_filter_cutoff_hz = 7000


func _ready() -> void:
	add_to_group(&"conversation_voices")


func silence() -> void:
	stop()
	stream = null


func say(line: String, direct := true) -> float:
	var clip: AudioStream = recordings.get(line)
	if not clip:
		silence()
		return 0.0
	if stream == clip and playing:
		return clip.get_length() - get_playback_position()
	if direct:
		get_tree().call_group(&"conversation_voices", &"silence")
	else:
		# A crowd can react to the same incident. Let one nearby witness be heard
		# without interrupting another speaker or an activity in progress.
		silence()
		# The wide chase camera can sit 6.6 m behind a nearby listener.
		var listener := get_tree().get_first_node_in_group(&"player") as Node3D
		if not listener:
			listener = get_viewport().get_camera_3d()
		if listener and listener.global_position.distance_to(global_position) > 10.0:
			return 0.0
		for speaker in get_tree().get_nodes_in_group(&"conversation_voices"):
			if speaker.playing:
				return 0.0
	stream = clip
	if AudioServer.get_driver_name() != "Dummy":
		play()
	return clip.get_length()
