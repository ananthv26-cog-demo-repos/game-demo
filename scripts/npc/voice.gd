extends AudioStreamPlayer3D
## One spatial channel per speaker. Unrecorded reactions interrupt the previous line.

var recordings: Dictionary


func _init(lines: Dictionary) -> void:
	recordings = lines
	position.y = 1.55
	unit_size = 5.0
	max_distance = 16.0
	max_db = 0.0
	attenuation_filter_cutoff_hz = 7000


func _ready() -> void:
	add_to_group(&"conversation_voices")


func silence() -> void:
	stop()
	stream = null


func say(line: String) -> float:
	var clip: AudioStream = recordings.get(line)
	if not clip:
		silence()
		return 0.0
	if stream == clip and playing:
		return clip.get_length() - get_playback_position()
	# Don't cut off an introduction just because a closer guest walked by.
	get_tree().call_group(&"conversation_voices", &"silence")
	stream = clip
	if AudioServer.get_driver_name() != "Dummy":
		play()
	return clip.get_length()
