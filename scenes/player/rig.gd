extends Node3D

const DIRECTORY := "res://assets/models/characters/"

var punch_time := 0.0
var skeleton: Skeleton3D
var _model: Node3D
var _phase := 0.0
var _swim := 0.0
var _duck := 0.0
var _bind := {}


func _ready() -> void:
	set_outfit("casual")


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
		add_child(next)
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
func _turn(key: String, angles: Vector3) -> void:
	var bone: Array = _bind[key]
	var turn := Quaternion.from_euler(angles * PI / 180)
	skeleton.set_bone_pose_rotation(bone[0], (bone[1] * turn * bone[2]).normalized())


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
