extends RefCounted


static func play(source: AudioStreamPlayer3D, db: float, pitch := 1.0) -> void:
	source.volume_db = db
	source.max_db = db
	source.pitch_scale = pitch
	# Skip the real-time mixer in silent headless simulations, but allow audio captures.
	if AudioServer.get_driver_name() != "Dummy" or AudioServer.get_bus_effect_count(0) > 0:
		source.play()
