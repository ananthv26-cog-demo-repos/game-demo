extends Node3D

const DIRECTORY := "res://assets/models/characters/"

var punch_time := 0.0
var grip_suit := false
var skeleton: Skeleton3D
var _model: Node3D
var _phase := 0.0
var _swim := 0.0
var _duck := 0.0
var _bind := {}
var _contact := AudioStreamPlayer3D.new()


func _ready() -> void:
	set_outfit("casual")
	_contact.unit_size = 2
	_contact.max_distance = 12
	_contact.volume_db = -9
	add_child(_contact)


func set_outfit(id: String) -> bool:
	var outfits := [{"id": "casual", "file": "protagonist_casual.glb"}]
	var manifest := DIRECTORY + "outfits.json"
	if FileAccess.file_exists(manifest):
		outfits = JSON.parse_string(FileAccess.get_file_as_string(manifest)).outfits
	for outfit in outfits:
		if outfit.id != id:
			continue
		if not ResourceLoader.exists(DIRECTORY + outfit.file):
			return false
		var next := (load(DIRECTORY + outfit.file) as PackedScene).instantiate() as Node3D
		if _model:
			_model.free()
		_model = next
		grip_suit = "climb" in outfit.get("tags", [])
		add_child(next)
		move_child(next, 0)
		skeleton = next.find_children("*", "Skeleton3D")[0]
		_bind.clear()
		for i in skeleton.get_bone_count():
			var key := skeleton.get_bone_name(i).trim_prefix("mixamorig_")
			var basis := skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
			var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
			_bind[key] = [i, rest * basis.inverse(), basis]
		animate(0, 0, false, false, true)
		return true
	return false


# Convert model-space joint turns into each outfit's own local bind frame.
func _turn(key: String, angles: Vector3, target: Skeleton3D = skeleton) -> void:
	_pose(target, key, Quaternion.from_euler(angles * PI / 180))


func _pose(target: Skeleton3D, key: String, turn: Quaternion) -> void:
	var bone: Array = _bind[key]
	target.set_bone_pose_rotation(bone[0], (bone[1] * turn * bone[2]).normalized())


# Pose a visual copy of the active outfit without moving the on-foot controller.
func seated_model() -> Node3D:
	var seated := (load(_model.scene_file_path) as PackedScene).instantiate() as Node3D
	var bones := seated.find_children("*", "Skeleton3D")[0] as Skeleton3D
	bones.reset_bone_poses()
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		_turn(prefix + "UpLeg", Vector3(-86, 0, -side * 4), bones)
		_turn(prefix + "Leg", Vector3(29, 0, 0), bones)
		_turn(prefix + "Foot", Vector3(-10, 0, 0), bones)
		var spread := Quaternion(Vector3.BACK, deg_to_rad(-side * 68))
		var inward := Quaternion(Vector3.UP, deg_to_rad(-side * 18))
		_pose(bones, prefix + "Arm", inward * Quaternion(Vector3.RIGHT, deg_to_rad(-53)) * spread)
		var elbow := Quaternion(spread.inverse() * Vector3.RIGHT, deg_to_rad(-50))
		_pose(bones, prefix + "ForeArm", elbow)
	return seated


func animate(delta: float, speed: float, swimming: bool, crouch: bool, grounded: bool) -> void:
	if not skeleton:
		return
	_swim = move_toward(_swim, float(swimming), 4 * delta)
	_duck = move_toward(_duck, float(crouch), 7 * delta)
	punch_time = maxf(0, punch_time - delta)
	_phase += delta * ((3.0 + speed) if swimming else (4.0 + speed * 1.7))
	var gait := clampf(speed / 5.5, 0, 1)
	var stroke := _swim * clampf(speed / 1.8, 0, 1)
	var bob := sin(_phase * 2) * (0.008 + gait * 0.035)
	_model.position.y = bob - 0.51 * _duck + stroke * 0.18
	_turn("Hips", Vector3(60 * stroke, sin(_phase) * 6 * gait, 0))
	_turn("Spine", Vector3(10 * gait + 24 * _duck, -sin(_phase) * 12 * gait, 0))
	_turn("Head", Vector3(-48 * stroke - 12 * _duck, 0, 0))
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		var swing := side * sin(_phase) * gait
		var bend := maxf(0, side * cos(_phase)) * gait
		var reach := sin(PI * punch_time / 0.35) if side == -1 else 0.0
		var airborne := float(not grounded and not swimming)
		var thigh := -40 * swing - 60 * _duck - (25 + side * 23) * airborne
		_turn(prefix + "UpLeg", Vector3(lerpf(thigh - 18 * bend, swing * 15, stroke), 0, -side * 4))
		_turn(prefix + "Leg", Vector3(50 * bend + 114 * _duck + 36 * airborne, 0, 0))
		_turn(prefix + "Foot", Vector3(-50 * _duck - 8 * swing, 0, 0))
		var arm := lerpf(31 * swing - 90 * reach, -90 + side * sin(_phase) * 80, stroke)
		var spread := 61 - 27 * airborne - 32 * _swim - 20 * stroke * side * cos(_phase)
		var turn := Quaternion(Vector3.RIGHT, deg_to_rad(arm)) * Quaternion(Vector3.BACK, deg_to_rad(-side * spread))
		_turn(prefix + "Arm", turn.get_euler() * 180 / PI)
		_turn(prefix + "ForeArm", Vector3(-(16 + 39 * gait) * (1 - reach), 0, -side * 7))
		_turn(prefix + "Hand", Vector3.ZERO)


func climb(travel: Vector3, mantle: float) -> void:
	var stride := travel.length() * (-1 if travel.y < 0 else 1)
	var previous := cos(_phase)
	_phase += stride * PI / 0.72 * (1 - mantle)
	if signf(previous) != signf(cos(_phase)) and AudioServer.get_driver_name() != "Dummy":
		if not _contact.stream:
			_contact.stream = _grip_sound()
		var side := signf(sin(_phase))
		_contact.position = Vector3(-side * 0.25, 1.55, -0.38)
		_contact.pitch_scale = 1 + side * 0.055
		_contact.play()
	# Press down on the lip and bring one knee through, then stand from a crouch.
	_duck = mantle
	_model.position.y = lerpf(-0.08 + 0.025 * cos(_phase * 2), -0.51, mantle)
	var twist := sin(_phase) * (1 - mantle)
	_turn("Hips", Vector3(0, 4 * twist, 0))
	_turn("Spine", Vector3(13 + 34 * mantle, -6 * twist, 0))
	_turn("Head", Vector3(-32 - 15 * mantle, 0, 0))
	for side: int in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		var reach := side * sin(_phase)
		_turn(prefix + "UpLeg", Vector3(lerpf(-40 + 20 * reach, -69 - 21 * side, mantle), 0, -side * 8))
		_turn(prefix + "Leg", Vector3(lerpf(37 - 33 * reach, 117, mantle), 0, 0))
		_turn(prefix + "Foot", Vector3(lerpf(12 + 10 * reach, -46, mantle), 0, 0))
		var pitch := lerpf(-78 - 33 * reach, -49, mantle)
		var bend := lerpf(-73 + 23 * reach + 13 * reach * reach, -22, mantle)
		var spread := Quaternion(Vector3.BACK, deg_to_rad(-side * 76))
		var arm := Quaternion(Vector3.RIGHT, deg_to_rad(pitch)) * spread
		_turn(prefix + "Arm", arm.get_euler() * 180 / PI)
		var hinge := spread.inverse() * Vector3.RIGHT
		_turn(prefix + "ForeArm", Quaternion(hinge, deg_to_rad(bend)).get_euler() * 180 / PI)
		var wrist := lerpf(-193, -137, mantle) - pitch - bend
		_turn(prefix + "Hand", Quaternion(hinge, deg_to_rad(wrist)).get_euler() * 180 / PI)


func latch() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		_contact.position = Vector3.UP * 2
		_contact.stream = _grip_sound()
		_contact.pitch_scale = 0.75
		_contact.play()


func hang(delta: float, speed: float) -> void:
	_phase += delta * 4.2
	_model.position.y = 0
	_turn("Hips", Vector3(0, 0, sin(_phase) * 3))
	_turn("Spine", Vector3(4, 0, -sin(_phase) * 3))
	_turn("Head", Vector3(12, 0, 0))
	for side in [1, -1]:
		var prefix := "Left" if side == 1 else "Right"
		_turn(prefix + "Arm", Vector3(-8, 0, side * 80))
		_turn(prefix + "ForeArm", Vector3(0, 0, side * 15))
		_turn(prefix + "Hand", Vector3(-50, 0, 0))
		_turn(prefix + "UpLeg", Vector3(-20 + speed * 2 + side * sin(_phase) * 12, 0, -side * 6))
		_turn(prefix + "Leg", Vector3(45 + side * 16, 0, 0))
		_turn(prefix + "Foot", Vector3(15, 0, 0))


# A rubber pad seating, then a short mechanical latch.
func _grip_sound() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * 3308)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2084
	for i in 3308:
		var t := float(i) / sound.mix_rate
		var sample := 0.6 * sin(TAU * (154 - 480 * t) * t) * exp(-36 * t)
		if t > 0.024:
			var click := t - 0.024
			sample += (0.22 * sin(TAU * 970 * click) + rng.randf_range(-0.3, 0.3)) * exp(-105 * click)
		samples.encode_s16(i * 2, roundi(sample * 32767))
	sound.data = samples
	return sound
