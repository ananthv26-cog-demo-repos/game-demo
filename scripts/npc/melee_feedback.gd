extends CanvasLayer

var _flash := ColorRect.new()
var _fade: Tween
var _swing := _make_sound(false)
var _impact := _make_sound(true)


func _ready() -> void:
	layer = 5
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color.TRANSPARENT
	add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func health_changed(health: int) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	if health == 0:
		_fade.tween_property(_flash, "color", Color("#090713"), 0.45)
	else:
		if health < 100:
			_flash.color = Color(0.82, 0.09, 0.02, 0.21)
		_fade.tween_property(_flash, "color:a", 0.0, 0.32)


func swing(actor: CharacterBody3D) -> void:
	_play(actor, _swing, -6)


func impact(actor: CharacterBody3D) -> void:
	_play(actor, _impact, 0)


func _play(actor: CharacterBody3D, clip: AudioStream, volume: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = clip
	sound.unit_size = 4.0
	sound.max_distance = 24.0
	sound.pitch_scale = randf_range(0.92, 1.07)
	sound.volume_db = volume
	add_child(sound)
	sound.global_position = actor.global_position + Vector3.UP * 1.3
	sound.finished.connect(sound.queue_free)
	sound.play()


# Filtered fabric rush; add a short slap and descending body thump on contact.
func _make_sound(contact: bool) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 22050
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	var noise := RandomNumberGenerator.new()
	noise.seed = 2084
	var samples := PackedByteArray()
	var frames := int(clip.mix_rate * 0.22)
	samples.resize(frames * 2)
	var rustle := 0.0
	for i in frames:
		var t := float(i) / clip.mix_rate
		var white := noise.randf_range(-1.0, 1.0)
		rustle = lerpf(rustle, white, 0.14)
		var value := rustle * exp(-pow((t - 0.10) / 0.044, 2.0))
		if contact:
			var thump := sin(TAU * (62.0 * t + 1.4 * (1.0 - exp(-80.0 * t))))
			value = (0.68 * thump + rustle) * exp(-27.0 * t) + 0.42 * white * exp(-90.0 * t)
		samples.encode_s16(i * 2, int(tanh(value) * 32000))
	clip.data = samples
	return clip
