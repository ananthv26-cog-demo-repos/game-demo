extends RefCounted
## Upper-body layer shared by the street cast and both player outfits.

const CONTACT := 0.14
const RECOVER := 0.36
const GUARD := 1.15
const Fists := preload("res://scripts/animation/fists.gd")

var _fists := Fists.new()
var _guard := 0.0
var _hold := 0.0
var _arm := -1
var _elapsed := RECOVER
var _recoil := 0.0


func punch(chain := true) -> void:
	_arm = -_arm if chain and _hold > 0 else -1
	_elapsed = 0.0
	_hold = GUARD


func flinch() -> void:
	_recoil = 0.26
	_hold = GUARD


func reset() -> void:
	_elapsed = RECOVER
	_guard = 0.0
	_hold = 0.0
	_recoil = 0.0
	_fists.release()


func striking() -> bool:
	return _elapsed < RECOVER


func apply(rig: Skeleton3D, delta: float, defending := false) -> void:
	if not defending and _hold <= 0 and _guard <= 0:
		return
	_elapsed += delta
	_hold = maxf(0, _hold - delta)
	_recoil = maxf(0, _recoil - delta)
	var up := defending or _hold > 0
	_guard = move_toward(_guard, float(up), delta * (12 if up else 4))
	if _guard > 0.4 and rig:
		_fists.close(rig)
	else:
		_fists.release()
	if _guard <= 0 or not rig:
		return

	# Hold through the contact tick, including when the actor ticks before combat.
	var reach := smoothstep(0.02, CONTACT - 0.02, _elapsed) * (1 - smoothstep(CONTACT + 0.04, RECOVER, _elapsed))
	var twist := -_arm * 0.29 * reach
	var recoil := sin(_recoil / 0.26 * PI)
	_pose(rig, "Spine", Quaternion.from_euler(Vector3(0.08 + 0.12 * reach - 0.28 * recoil, twist, 0)))
	_pose(rig, "Head", Quaternion.from_euler(Vector3(0.04 - 0.16 * recoil, -twist, -0.12 * recoil)))
	for side: int in [-1, 1]:
		var hand := "Right" if side < 0 else "Left"
		var jab := reach if side == _arm else 0.0
		var spread := Quaternion(Vector3.BACK, -side * lerpf(1.27, 1.33, jab))
		var shoulder := Quaternion(Vector3.RIGHT, lerpf(-0.52, -1.64, jab)) * spread
		var elbow := Quaternion(spread.inverse() * Vector3.RIGHT, lerpf(-1.92, -0.12, jab))
		elbow *= Quaternion(Vector3.BACK, -side * lerpf(0.41, 0.12, jab))
		_pose(rig, hand + "Arm", shoulder)
		_pose(rig, hand + "ForeArm", elbow)
		_pose(rig, hand + "Hand", Quaternion(Vector3.RIGHT, 1.15 * jab))


func _pose(rig: Skeleton3D, joint: String, turn: Quaternion) -> void:
	var bone := rig.find_bone("mixamorig_" + joint)
	var rest := rig.get_bone_rest(bone).basis.get_rotation_quaternion()
	var bind := rig.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var pose := (rest * bind.inverse() * turn * bind).normalized()
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(pose, _guard))
