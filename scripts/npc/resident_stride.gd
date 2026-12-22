extends RefCounted
## Adapt the residents' in-place Walking clip without stretching the rig.
## In the imported skeleton's space, forward is +Z.

# Measured ankle travel during flat-foot support, in leg lengths per clip second.
const SUPPORT_RATE := 1.89

var _rig: Skeleton3D
var _hips: int
var _legs: Array[Leg]
var _pace: float
var _relaxed: Dictionary[int, Quaternion] = {}


func _init(rig: Skeleton3D) -> void:
	_rig = rig
	_hips = rig.find_bone("mixamorig_Hips")
	for side in ["Left", "Right"]:
		var leg := Leg.new(rig, side)
		_legs.append(leg)
		_pace += (leg.thigh + leg.shin) * SUPPORT_RATE * 0.5
		for joint in ["Arm", "ForeArm"]:
			var id := rig.find_bone("mixamorig_" + side + joint)
			_relaxed[id] = rig.get_bone_pose_rotation(id)


func advance(player: AnimationPlayer, delta: float, speed: float, floor_normal: Vector3) -> void:
	# Slow walkers take shorter steps rather than playing a long stride in slow motion.
	var normal := (_rig.global_basis.inverse() * floor_normal).normalized()
	var incline := Vector2(normal.x, normal.z).length()
	var cadence := clampf(0.56 + 0.48 * speed / _pace + 0.36 * incline, 0.78, 1.16)
	var stride := clampf(speed / (_pace * cadence), 0.2, 1.1)
	player.advance(delta * speed / (_pace * stride))
	var grade := Basis(Quaternion(Vector3.UP, normal))
	var hips := _rig.get_bone_global_pose(_hips)
	var rest := _rig.get_bone_global_rest(_hips).origin
	var offset := (rest - hips.origin) * (1.0 - minf(stride, 1.0))
	offset.y *= 1.4
	offset.y -= 0.08 * incline
	# Bias footfalls up the grade: the downhill leg otherwise runs out of reach.
	var uphill := Vector3.UP.slide(normal) * rest.y * 0.64
	for leg in _legs:
		leg.sample(_rig, stride, grade, uphill)
		offset.y = minf(offset.y, leg.reach_limit(offset))
	_rig.set_bone_pose_position(_hips, hips.origin + offset)
	for leg in _legs:
		leg.plant(_rig, hips.basis, offset)
	for id in _relaxed:
		var swing := _relaxed[id].slerp(_rig.get_bone_pose_rotation(id), stride * 0.78)
		_rig.set_bone_pose_rotation(id, swing)


class Leg:
	var thigh: float
	var shin: float
	var _hip: int
	var _knee: int
	var _ankle: int
	var _upper: Transform3D
	var _lower: Transform3D
	var _shoe: Transform3D
	var _target: Transform3D

	func _init(rig: Skeleton3D, side: String) -> void:
		var prefix := "mixamorig_" + side
		_hip = rig.find_bone(prefix + "UpLeg")
		_knee = rig.find_bone(prefix + "Leg")
		_ankle = rig.find_bone(prefix + "Foot")
		thigh = rig.get_bone_rest(_knee).origin.length()
		shin = rig.get_bone_rest(_ankle).origin.length()

	func sample(rig: Skeleton3D, stride: float, grade: Basis, uphill: Vector3) -> void:
		_upper = rig.get_bone_global_pose(_hip)
		_lower = rig.get_bone_global_pose(_knee)
		_shoe = rig.get_bone_global_pose(_ankle)
		var at := _shoe.origin
		at.z *= stride
		# Keep the clip's heel roll and toe-off; lower only the airborne part.
		var clearance := at.y - rig.get_bone_global_rest(_ankle).origin.y - 0.055
		at.y -= maxf(clearance, 0.0) * (1.0 - stride) * 0.6
		_target = Transform3D(grade * _shoe.basis, grade * at + uphill)

	# Lower the pelvis on hills so neither knee has to lock to reach the ground.
	func reach_limit(offset: Vector3) -> float:
		var gap := _upper.origin - _target.origin
		var horizontal := Vector2(gap.x + offset.x, gap.z + offset.z)
		var reach := thigh + shin - 0.002
		return sqrt(maxf(0.0, reach * reach - horizontal.length_squared())) - gap.y

	func plant(rig: Skeleton3D, hips: Basis, offset: Vector3) -> void:
		var span := _target.origin - (_upper.origin + offset)
		var axis := span.normalized()
		var along := (thigh * thigh - shin * shin + span.length_squared()) / (2.0 * span.length())
		var bend := sqrt(maxf(0.0, thigh * thigh - along * along))
		var knee := axis * along + Vector3.BACK.slide(axis).normalized() * bend
		var upper := _aim(_upper, _lower, knee)
		var lower := _aim(_lower, _shoe, span - knee)
		rig.set_bone_pose_rotation(_hip, (hips.inverse() * upper).get_rotation_quaternion())
		rig.set_bone_pose_rotation(_knee, (upper.inverse() * lower).get_rotation_quaternion())
		rig.set_bone_pose_rotation(_ankle, (lower.inverse() * _target.basis).get_rotation_quaternion())

	func _aim(bone: Transform3D, child: Transform3D, direction: Vector3) -> Basis:
		var original := (child.origin - bone.origin).normalized()
		return Basis(Quaternion(original, direction.normalized())) * bone.basis
