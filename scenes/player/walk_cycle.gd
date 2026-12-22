extends RefCounted

const Pose := preload("res://scripts/animation/outfit_pose.gd")
const MOTION := preload("res://assets/models/characters/outfit_walk.glb")
const STRIDE := 1.38 # Meters of travel between successive plants of the same shoe.

var _rotations: Array[Array] = []
var _positions := PackedVector3Array()
var _hips: int
var _left_arm := PackedInt32Array()
var _right_arm := PackedInt32Array()
var _legs: Array[Leg] = []


# Retarget once on dressing, not on every physics tick. The source rig never renders.
func _init(target: Skeleton3D) -> void:
	var motion := MOTION.instantiate() as Node3D
	motion.hide()
	target.add_child(motion)
	var source: Skeleton3D = motion.find_children("*", "Skeleton3D")[0]
	var player: AnimationPlayer = motion.find_child("AnimationPlayer")
	player.play(&"Walking")
	player.pause()
	_hips = target.find_bone(Pose.HIPS)
	for side in ["Left", "Right"]:
		_legs.append(Leg.new(target, side))
		var arm := _left_arm if side == "Left" else _right_arm
		for joint in ["Arm", "ForeArm", "Hand"]:
			arm.append(target.find_bone("mixamorig_" + side + joint))
	var duration := player.current_animation_length
	var count := roundi(duration * 30)
	for frame in count:
		player.seek(duration * frame / count, true)
		Pose.apply(target, Pose.capture(source))
		# Soften the clip's straight reach without moving the wrist far from the hip.
		for arm in [_left_arm, _right_arm]:
			_rotate(target, arm[0], Vector3.RIGHT, 10)
			_rotate(target, arm[1], Vector3.RIGHT, -20)
			_rotate(target, arm[2], Vector3.RIGHT, 11)
		var rotations: Array[Quaternion] = []
		for bone in target.get_bone_count():
			rotations.append(target.get_bone_pose_rotation(bone))
		_rotations.append(rotations)
		_positions.append(target.get_bone_pose_position(_hips))
	motion.free()


func _rotate(sk: Skeleton3D, bone: int, axis: Vector3, degrees: float) -> void:
	var local := sk.get_bone_global_pose(bone).basis.inverse() * axis
	var turn := Quaternion(local.normalized(), deg_to_rad(degrees))
	sk.set_bone_pose_rotation(bone, (sk.get_bone_pose_rotation(bone) * turn).normalized())


func _sample_walk(target: Skeleton3D, phase: float, weight: float, punch: float) -> void:
	var sample := phase / TAU * _rotations.size()
	var frame := floori(sample)
	var next := (frame + 1) % _rotations.size()
	var t := sample - frame
	var hips := _positions[frame].lerp(_positions[next], t)
	hips.x *= 0.65
	hips.y = target.get_bone_rest(_hips).origin.y - 0.045 + 0.023 * cos(2 * phase)
	target.set_bone_pose_position(_hips, target.get_bone_pose_position(_hips).lerp(hips, weight))
	for bone in target.get_bone_count():
		var rotation: Quaternion = _rotations[frame][bone]
		rotation = rotation.slerp(_rotations[next][bone], t)
		var amount := weight
		if bone in _left_arm or bone in _right_arm:
			amount *= 0.74
			if bone in _right_arm:
				amount *= 1.0 - punch
		target.set_bone_pose_rotation(bone, target.get_bone_pose_rotation(bone).slerp(rotation, amount))
	for leg in _legs:
		leg.place(target, phase / TAU, weight)
	# At heel strike the incoming foot still needs clearance before it plants.
	var index := 0 if _legs[0].supporting else 1
	var support := _legs[index]
	var moving := _legs[1 - index] if support.anchor.is_finite() else support
	var clearance := _legs[0].goal.x - _legs[1].goal.x
	moving.goal.x += moving.side * maxf(0, 0.13 - clearance)
	if weight >= 0.95 and not support.anchor.is_finite():
		support.anchor = target.to_global(support.goal)
		support.heading = target.global_basis


# The sprint can brake before it fully blends into the walk. Use actual
# ankle positions, not the earlier sprint phase, to finish the last step.
func finish_step(target: Skeleton3D) -> float:
	var left := target.get_bone_global_pose(_legs[0].foot).origin
	var right := target.get_bone_global_pose(_legs[1].foot).origin
	var index := 0 if left.y < right.y else 1
	var planted := _legs[index]
	var moving := _legs[1 - index]
	var contact := left if index == 0 else right
	var lead := planted.side * (1.0 if left.z > right.z else -1.0)
	planted.stance.x = planted.side * clampf(planted.side * contact.x, 0.1, 0.18)
	planted.stance.z = lead * clampf(lead * contact.z, 0.02, 0.30)
	moving.stance.x = moving.side * 0.148
	moving.stance.z = -lead * 0.10
	return planted.side


func blend(target: Skeleton3D, phase: float, weight: float, punch: float, lean: float, breath: float) -> void:
	if weight > 0:
		_sample_walk(target, phase, weight, punch)
	else:
		for leg in _legs:
			leg.anchor = Vector3.INF
		if lean == 0:
			return
	var pelvis := target.get_bone_pose_position(_hips)
	pelvis.x += lean * (0.048 + breath * 0.005)
	pelvis.y -= absf(lean) * 0.019
	target.set_bone_pose_position(_hips, pelvis)
	# Carry the same knee solution through the stop. Both soles stay fixed
	# during the idle weight shift instead of following the hips sideways.
	var plant := weight + absf(lean)
	if lean != 0:
		for leg in _legs:
			leg.settle(target, signf(lean), absf(lean) / plant)
	# Keep both ankles within reach without locking the leading knee straight.
	var drop := maxf(0, maxf(_legs[0].hip_drop(target), _legs[1].hip_drop(target)))
	target.set_bone_pose_position(_hips, pelvis - Vector3.UP * drop * plant)
	for leg in _legs:
		leg.solve(target, plant)


# The clip faces +Z in skeleton space. A planted shoe must not orbit the
# pelvis when the player turns; carry its world contact until toe-off.
class Leg:
	var thigh: int
	var knee: int
	var foot: int
	var side: float
	var supporting: bool
	var upper: float
	var lower: float
	var anchor := Vector3.INF
	var heading: Basis
	var goal: Vector3
	var stance: Vector3
	var orientation: Basis

	func settle(sk: Skeleton3D, loaded: float, amount: float) -> void:
		var rest := sk.get_bone_global_rest(foot)
		goal = goal.lerp(stance, amount)
		if loaded != side:
			goal.y += 0.055 * sin(PI * amount)
		var turnout := 0.09 if loaded == side else 0.21
		orientation = orientation.slerp(Basis(Vector3.UP, side * turnout) * rest.basis, amount)

	func _init(sk: Skeleton3D, name: String) -> void:
		side = 1.0 if name == "Left" else -1.0
		thigh = sk.find_bone("mixamorig_" + name + "UpLeg")
		knee = sk.find_bone("mixamorig_" + name + "Leg")
		foot = sk.find_bone("mixamorig_" + name + "Foot")
		var rest := sk.get_bone_global_rest(foot).origin
		stance = Vector3(side * 0.148, rest.y, rest.z - side * 0.087)
		upper = sk.get_bone_rest(knee).origin.length()
		lower = sk.get_bone_rest(foot).origin.length()

	func place(sk: Skeleton3D, cycle: float, weight: float) -> void:
		# Heel strikes are a quarter cycle either side of the clip's first frame.
		var step := wrapf(cycle - side * 0.25, 0, 1)
		var swing := maxf(0, step * 2 - 1)
		supporting = step < 0.5
		var reach := STRIDE * (0.23 - step + smoothstep(0, 1, swing))
		var rest := sk.get_bone_global_rest(foot)
		goal = Vector3(side * 0.105, rest.origin.y, reach)
		var pivot := Basis.IDENTITY
		if swing > 0.5:
			anchor = Vector3.INF
		elif anchor.is_finite():
			var planted := sk.to_local(anchor)
			var hold := (1.0 - smoothstep(0.0, 0.5, swing)) * smoothstep(0.0, 0.95, weight)
			goal.x = lerpf(goal.x, side * clampf(side * planted.x, -0.13, 0.36), hold)
			goal.z = lerpf(goal.z, clampf(planted.z, -0.41, 0.34), hold)
			pivot = pivot.slerp(sk.global_basis.inverse() * heading, hold)
		var toe_off := smoothstep(0.36, 0.56, step) - smoothstep(0.62, 0.94, step)
		var heel_strike := 1.0 - smoothstep(0.0, 0.12, step) + smoothstep(0.62, 0.94, step)
		var pitch := 0.4 * toe_off - 0.12 * heel_strike
		orientation = pivot * Basis(Vector3.RIGHT, pitch) * rest.basis
		goal.y += sin(PI * swing) * 0.048 + absf(sin(pitch)) * (0.16 if pitch > 0 else 0.08)

	func hip_drop(sk: Skeleton3D) -> float:
		var offset := sk.get_bone_global_pose(thigh).origin - goal
		var span := upper + lower - 0.008
		return offset.y - sqrt(maxf(0.0, span * span - offset.x * offset.x - offset.z * offset.z))

	func solve(sk: Skeleton3D, weight: float) -> void:
		var hip := sk.get_bone_global_pose(thigh).origin
		var axis := (goal - hip).normalized()
		var distance := minf(hip.distance_to(goal), upper + lower)
		var along := (upper * upper - lower * lower + distance * distance) / (2 * distance)
		var pole := Vector3(side * 0.12, 0, 1).slide(axis).normalized()
		var bend := hip + axis * along + pole * sqrt(maxf(0, upper * upper - along * along))
		_aim(sk, thigh, knee, bend, weight)
		_aim(sk, knee, foot, goal, weight)
		var local := sk.get_bone_global_pose(knee).basis.inverse() * orientation
		sk.set_bone_pose_rotation(foot, sk.get_bone_pose_rotation(foot).slerp(local.get_rotation_quaternion(), weight))

	func _aim(sk: Skeleton3D, bone: int, child: int, point: Vector3, weight: float) -> void:
		var transform := sk.get_bone_global_pose(bone)
		var current := sk.get_bone_rest(child).origin.normalized()
		var desired := (transform.affine_inverse() * point).normalized()
		var turn := Quaternion.IDENTITY.slerp(Quaternion(current, desired), weight)
		sk.set_bone_pose_rotation(bone, (sk.get_bone_pose_rotation(bone) * turn).normalized())
